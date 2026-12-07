# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

**AI Chat** — Flutter client of a pet-project chat with an LLM. Answers are streamed token by token
over a WebSocket; chats and history live on the Go server in `../server` (SQLite), which proxies
Gemini. The client lists chats and loads history over REST, and sends questions / receives tokens /
cancels generation over a single WebSocket.

The full plan, the WebSocket protocol and the step-by-step roadmap are in `../docs/PLAN.md` — read the
relevant section before working on a step. The protocol there is the contract both sides are written
against: don't change message shapes on one side only.

The app was created from the `flutter_starter` template. **Preserve its architecture.** The patterns
below are load-bearing. Do not swap them for alternatives (no GetIt, no Riverpod, no go_router, no
second `Talker`). If a pattern seems wrong, raise it — don't silently replace it.

## Commands

Flutter is pinned via FVM (`.fvmrc`, currently 3.50.0). The global Flutter on this machine is older —
prefix commands with `fvm` (or put `.fvm/flutter_sdk/bin` first in `PATH`; Makefile targets call plain
`flutter`/`dart`). Most tasks have Makefile targets.

```bash
# First run on a fresh clone: config/*.json are gitignored, create them from *.example.json
make config

# Run (flavor is mandatory — the app will not build without --dart-define-from-file)
make run                       # development
flutter run --flavor development --dart-define-from-file=config/development.json
flutter run --flavor production  --dart-define-from-file=config/production.json

# Local server for development (mock LLM, no Gemini quota spent)
cd ../server && cp .env.example .env && make run

# Codegen — after touching models, blocs, routes or assets
make runner                    # dart run build_runner build -d
make watch-runner

# Localization only
flutter gen-l10n

# Checks (run all three before declaring work done)
flutter analyze                # no issues at all, infos included
flutter test
dart fix --apply               # --dry-run first; it may rewrite imports across the app

# Build
make build-android             # appbundle, production
make build-ios                 # ipa, production
make shorebird-android         # / make shorebird-ios
```

Verification bar for any change: `flutter analyze` clean, `flutter test` green, and for changes
touching platform config or assets — an actual build
(`flutter build apk --debug --flavor development --dart-define-from-file=config/development.json`).

**Material UI:** the app imports `package:material_ui` / `package:cupertino_ui`, never
`package:flutter/material.dart` / `cupertino.dart` (deprecated since Flutter 3.47). The generated
`AppLocalizations.localizationsDelegates` still registers the legacy `flutter_localizations` delegates,
which `material_ui` widgets don't see — pass `appLocalizationsDelegates`
(`core/constant/l10n/app_localizations_delegates.dart`) to `localizationsDelegates` instead. A
dependency that still builds legacy `Material` / `Theme` (e.g. `smooth_sheets` before 1.4) breaks
`material_ui` widgets under it with "No Material widget found" — upgrade it rather than mixing.

## Project specifics

### Environments & server addresses

Values come from `config/<flavor>.json` via `--dart-define-from-file` and are read only through
`Config` (`String.fromEnvironment`), never inline in code:

| Key | development | production |
|---|---|---|
| `API_BASE_URL` | `http://localhost:8080/api/` | `https://<domain>/api/` (VPS, backlog) |
| `WS_URL` | `ws://localhost:8080/ws` | `wss://<domain>/ws` |
| `APP_TOKEN` | `dev` (matches `../server/.env.example`) | secret, never committed |

- `config/development.json` and `config/production.json` are **gitignored** because of `APP_TOKEN`;
  `config/*.example.json` are committed. Adding a key → add it to both examples.
- `Config.apiBaseUrl` / `Config.wsUrl` replace `localhost` with `10.0.2.2` on Android (the emulator
  sees the host Mac there). iOS simulator uses `localhost` as is. A real device needs the Mac's LAN
  IP in the config; the server listens on `:8080`, not `localhost:8080`, for this reason.
- Cleartext `ws://`/`http://` in dev: `android:usesCleartextTraffic` in
  `android/app/src/debug/AndroidManifest.xml`; iOS has `NSAllowsLocalNetworking` and
  `NSLocalNetworkUsageDescription` (required on iOS 14+ to reach the Mac from a real device).

### Identity & authentication

No sign-in and no user model — the template's `auth` and `user` features were removed. Every REST
request and the WebSocket handshake carry `Authorization: Bearer <APP_TOKEN>` and
`X-Client-Id: <uuid>` (generated on first launch, stored in `FlutterSecureStorage`). The server shows
only the chats of that `client_id`. `APP_TOKEN` is extractable from the build — it protects the LLM
quota from random people, not from an attacker. A 401 from the server means a wrong `APP_TOKEN`
(`UnauthorizedException`), not an expired session. Real auth is in the backlog; the template's
`AuthGuard` / `TokenStorage` / `AuthInterceptor` can be brought back from `flutter_starter` then.

### Push notifications

Not planned. The template's `notification` feature and the Firebase dependencies were removed.

### Domain terms

- **Chat** — a conversation; created on the server by the first message (`chat_created`), never via
  REST. List: `GET /api/chats`, history: `GET /api/chats/{id}/messages`, `DELETE /api/chats/{id}`.
- **Message** — `role` `user` | `assistant`; server `status` `complete` | `streaming` | `cancelled` |
  `interrupted` | `error`. On the client `ChatMessage.status` adds `pending` and `failed`.
- **Request id** — UUID generated by the client for each `user_message`; it is also the id of the
  user message and ties `start` / `token` / `done` / `error` events to the request.
- **Generation** — one at a time per connection; a second `user_message` gets `error{busy}`.
  `cancel{id, keep?}` stops it, the partial answer is kept as `cancelled`. `keep` is how many
  characters (code points) the client had shown: the server keeps only those, even when generation
  had already finished while the client was still typing the answer out.
- WS events (server → client): `ready`, `chat_created`, `start`, `token`, `done`, `error`.
  Error codes: `bad_request`, `unauthorized`, `not_found`, `busy`, `rate_limited`, `provider_error`,
  `internal`.

### External services

Only our own server. Gemini is called by the server — the client never holds an LLM key. No
analytics, crash reporting, maps or payments.

### Chat-specific rules

- `core/ws` knows nothing about the chat protocol: it yields `Map<String, Object?>` and connection
  statuses. Protocol types (`ServerEvent`, `ClientCommand`) live in `packages/client_api`, mapping to
  domain models in `feature/chat/data/mappers`.
- Blocs see neither DTOs nor `WebSocketChannel` — only repository interfaces and domain models.
- Tokens are coalesced in the repository (~40 ms) so the bloc and markdown rendering don't run on
  every token; only the streaming message's widget rebuilds.

## Architecture

### Entry point & bootstrap

`lib/main.dart` → `MainRunner.run()` (`lib/src/feature/app/logic/runner.dart`):

1. Flutter bindings + native splash preserved
2. `FlutterError.onError` and `runZonedGuarded` wired to `AppLogger` (`lib/src/core/utils/logger.dart`)
3. `Bloc.observer = TalkerBlocObserver(talker: mainTalker)`
4. `DependenciesStorage.create()` — Dio, `FlutterSecureStorage`, `SharedPreferences`, `ClientApi`
5. `RepositoryStorage` — repositories (currently only settings)
6. `runApp(AppRoot(...))`
7. Any failure in that block → `runApp(AppError(error: error))`

New global initialization goes inside this sequence — not into widget `initState`.

### Layer layout

```
lib/src/
  core/          # Infrastructure shared by all features
    api/         #   ApiClient (Dio config)
    bloc/        #   DataBloc base class
    constant/    #   Config, UIConfig, generated assets, l10n
    database/    #   typed SharedPreferences DAOs
    extension/   #   BuildContext / Dio / String / num extensions
    model/       #   Exceptions, shared models, Dependencies & Repository storages
    router/      #   AppRouter, router builder, observer, custom pages
    theme/       #   AppTheme, AppPalette, typography, animations
    utils/       #   logger (mainTalker), apiCall, client id storage, modal helpers
    widget/      #   Reusable App* widgets + scope wrappers
  feature/<name>/
    bloc/        # BLoC + freezed event/state (part files)
    cubit/       # Cubit, when a full BLoC is overkill
    data/        #   repository/ + mappers/ (DTO ↔ domain)
    database/    # Feature SharedPreferences DAO
    model/       # freezed domain models, feature exceptions
    router/      # <Feature>Routes with tabRoutes / overlayRoutes
    scope/       # <Feature>Scope — DI + typed accessors
    view/        # Screens annotated with @RoutePage()
    widget/      # Feature-local widgets
```

Current features: `app` (bootstrap, routes, tab shell, side menu), `settings` (theme only), `chat`
(the dialog: REST history + WebSocket events, `ChatScreen`) and `chats` (chat list in the side menu,
deletion) — see `../docs/PLAN.md`, day 2, and `../docs/STEP_12_UI.md` for the UI decisions. `chats`
may depend on `chat` (it listens to `chat_created`, opens chats through `ChatScope`), never the
other way round.

Direction of dependencies: `feature/*` may import `core/*`; `core/*` must **not** import `feature/*`.
Cross-feature imports are allowed only for `model/`, `data/` and `scope/` — never another feature's
`view/` or `bloc/` internals.
The one exception is `app`: it assembles features and may import their `widget/` (`MainShell` puts
`ChatsDrawer` into `AppSideMenu`). `chat` opens the menu through `AppSideMenu.of(context)` from
`core` and knows nothing about `chats`.

### Dependency injection — scopes, not a service locator

Manual `InheritedWidget` scopes, composed in `AppRoot`:

```
DependenciesScope → RepositoryScope → AppScope( SettingsScope ) → AppConfiguration
```

Below them, the chat UI is assembled by `app`:

```
AppConfiguration  → MaterialApp.router(builder: KeyboardScope(child))   // one per app
MainWrapperPage   → ChatsScope( ChatScope( AutoRouter ) )               // shared by tabs
MainShell         → AppSideMenu(menu: ChatsDrawer(), child: AutoTabsRouter)
```

- `ChatScope` / `ChatsScope` sit above the tabs: the side menu opens a chat in the same `ChatScope`.
- `KeyboardScope` (`keyboard_controller`) must stay single and above the navigator: `ChatScreen`
  reads keyboard height from it, and the interactive dismiss only works with
  `Scaffold(resizeToAvoidBottomInset: false)` on every Scaffold up the tree (`MainShell` included).
- Widget tests get `KeyboardScope` from `pumpApp` (`test/helpers/pump_app.dart`); fakes of the chat
  and chats repositories are in `test/helpers/`.

Access through the `BuildContext` extensions in `core/extension/src/build_context.dart`:

```dart
context.dependencies   // IDependenciesStorage
context.repository     // IRepositoryStorage — context.repository.settings, ...
context.l10n           // AppLocalizations
context.theme / context.textTheme / context.colorScheme
```

A feature scope exposes state through `BlocScope`/`CubitScope` helpers rather than raw
`context.watch`, so widgets depend on values, not on bloc types:

```dart
class SomeScope extends StatelessWidget {
  static const BlocScope<SomeEvent, SomeState, SomeBloc> _scope = BlocScope();

  static ScopeData<Item?> get itemOf => _scope.select((state) => state.item);
  static NullaryScopeMethod get refresh =>
      _scope.nullary((context) => const SomeEvent.refresh());
}

// usage: final item = SomeScope.itemOf(context, listen: true);
```

New repositories are registered in `RepositoryStorage`; new low-level clients/storages in
`DependenciesStorage`. Both expose an `I*` interface — depend on the interface, not the impl.

### Navigation (Auto Route)

`AppRouter` (`core/router/app_router.dart`) is the root router, Cupertino transitions by default,
`replaceInRouteName: 'Screen|Page|Shell|Sheet,Route'` — so `ChatScreen` → `ChatRoute`.

```
AppRoutes (/)           → AppWrapperPage (place for scopes shared by all branches)
  └ MainRoutes          → MainWrapperPage (place for scopes/listeners shared by tabs)
      └ MainRoute       → MainShell (AutoTabsRouter, currently one Chat tab)
```

Each feature owns a `<Feature>Routes` class exposing `tabRoutes` (children of the tab shell) and,
when needed, `overlayRoutes` (pushed over the tabs). `MainRoutes` composes them.

**Adding a tab:** create the feature → add `...<Feature>Routes.tabRoutes` to `MainRoutes.routes` →
add the route to `MainShell._tabs` and an item to `AppBottomNavBar.items` (keep the order identical;
the bar renders only when there is more than one tab) → `make runner`.

`app_router.gr.dart` is generated. Never hand-edit it, and always rerun `build_runner` after touching
`@RoutePage()` or `@AutoRoute` — a stale `.gr.dart` is invisible to `flutter analyze` because
generated files are excluded from analysis, and it breaks the build instead.

### State management (BLoC)

- Reusable base in `core/bloc/`: `DataBloc<T, P>` (one resource, `DataEvent.fetch/update`,
  `DataState.idle/processing/successful/error`). The API has no pagination, so the template's
  `PaginatedDataBloc` was removed.
- Feature blocs either extend those bases or are plain `Bloc`s with freezed event/state in
  `part 'x_event.dart'` / `part 'x_state.dart'`.
- States are freezed sealed classes with an `idle / processing / successful / error` shape and
  convenience getters (`isProcessing`, `error`, …). Keep carried data on every state so the UI
  doesn't flicker on transitions. Exception: a screen with several independent state axes (the chat:
  history loading, connection, active generation) uses a single freezed class with fields instead —
  see `ChatState` in `../docs/PLAN.md`.
- Concurrency is explicit: `bloc_concurrency` transformers (`sequential`, `droppable`, `restartable`).
- Subscriptions are cancelled in `close()` (`cancel_subscriptions` and `close_sinks` are lint errors).
- `SetStateBlocMixin` exists for pushing states from an external stream.

### Data layer & error handling

Repositories return **domain models**, never DTOs. Mapping lives in `data/mappers/`
(`<entity>_api_mapper.dart` — DTO → domain, as extensions on the DTO).

Errors follow one hierarchy: `AppException` (`core/model/exceptions/`) → `ApiException`,
`NetworkException`, `UnauthorizedException`, plus feature exceptions such as `ChatException`.
Every REST call in a repository goes through `apiCall` (`core/utils/api_call.dart`) — no hand-written
`try`/`catch` per method. It:

- rethrows any `AppException` as is (including `NetworkException` / `UnauthorizedException`);
- converts `DioException` via `DioX.throwCustom`: network errors → `NetworkException`, 401 →
  `UnauthorizedException`, server `message` → `fromMessage(message)`, otherwise → `fallback`;
- logs anything else through `mainTalker.handle` (a mapper bug must not vanish silently) and rethrows
  it as `fallback`.

`ApiResponse.requireData()` (same file) unwraps the envelope; an empty `data` ends up as `fallback`.

Each repository has a private `_call` that binds the feature exception, so a method is just the call
and the mapping. The error type identifies the operation and is kept for server messages too:

```dart
@override
Future<List<ChatSummary>> getChats() => _call(ChatsErrorType.getChats, () async {
  final response = await _api.getChats();
  return response.requireData().map((c) => c.toDomain()).toList();
});

Future<T> _call<T>(ChatsErrorType type, Future<T> Function() body) => apiCall(
  body,
  fallback: ChatsException(type),
  fromMessage: (m) => ChatsException(type, m),
);
```

WebSocket errors do not throw: the server's `error` event is mapped to `ChatServerEvent.failed` carrying
a `ChatException` (`busy`, `rateLimited`, `provider`, otherwise `unknown`; see
`ws_error_code_api_mapper.dart`). `IChatRepository.send`/`cancel` throw `NetworkException` when the
socket is not connected.

Blocs catch the typed exception and put it into the error state; the UI localizes it via
`AppException.localized(context)` (`core/extension/src/app_exception_localized_ext.dart`, add a case
per feature exception) and shows it through `context.showMessage(...)`. Never surface a raw
`DioException` or `toString()` to the user.

### Database

- **SharedPreferences** — typed DAOs only (`TypedPreferencesDao`, see `SettingsDao`), never raw
  `getString`/`setInt` at call sites. Keys are namespaced with `Config.prefsNamespace`. Every DAO
  implements an `I*Dao` interface.
- **FlutterSecureStorage** — for `client_id` (`core/utils/client_id_storage.dart`, step 9).
- No SQL database: the template's Drift was removed. Chats and messages are **not** cached locally —
  the server is the source of truth.

### API client

`packages/client_api` is a separate package: Retrofit `ClientApi` + freezed/json DTOs, and (from step
8) the WebSocket protocol types. Endpoints and DTOs are added there, then `build_runner` is run
**inside that package**. `core/api/ApiClient` only configures Dio (timeouts, headers,
`TalkerDioLogger`); `Authorization` / `X-Client-Id` are added by `AuthHeadersInterceptor`
(`core/api/`) — the same headers `WsClient` sends in the handshake. REST responses use the envelope
`{"success": true, "data": …}` / `{"success": false, "message": "…"}`, which `ApiResponse<T>` already
understands.

### Theme & assets

`AppTheme` builds a Material 3 theme from `AppPalette` + `_createTextTheme()`. The system font is the
default: a project font is declared in `pubspec.yaml` and then referenced as
`fontFamily: FontFamily.<name>` in `_buildTheme()`. Colors go into `AppPalette`, never as inline
`Color(0x...)` in widgets; sizes/paddings/radii into `UIConfig`.

`assets/images/` contains only `.gitkeep` — required, an empty declared asset dir breaks the build.
`assets/splash/` (not a Flutter asset) holds the sources of the native splash: `logo.png` and
`android12.png` (1152×1152, content inside the central 768 px circle); after changing them or
`flutter_native_splash.yaml` run `make splash` and revert the whitespace-only reformat it makes to
`ios/Runner/Info.plist`. The splash is white like the app (no dark theme). `assets/icons/` holds only the SVGs the app uses — delete an icon together with its
last use. Assets are referenced through generated Flutter Gen constants (`Assets.icons.home.svg()`),
never by string path.

### Localization

ARB files in `lib/src/core/constant/l10n/arb/`, template `app_ru.arb`, `ru` is the only locale.
All user-facing strings go through `context.l10n` — no hardcoded UI text. Chat strings are prefixed
`chat…`. After editing: `flutter gen-l10n` (or `make runner`).
A new locale needs `app_<locale>.arb` plus an entry in `CFBundleLocalizations` in `ios/Runner/Info.plist`.

### Codegen paths (build.yaml)

`build.yaml` restricts builders to globs — **a file outside them is silently skipped by codegen**,
which is the most common "why isn't my `.freezed.dart` generated" trap:

- `freezed` → `feature/**/model/**`, `core/model/models/**`, `core/bloc/**`, `feature/**/bloc/**`,
  `feature/**/cubit/**`
- `json_serializable` → `feature/**/model/**`, `core/model/models/**`

Generated, never hand-edited: `*.g.dart`, `*.freezed.dart`, `*.gr.dart`,
`lib/src/core/constant/gen/`, `lib/src/core/constant/l10n/arb/app_localizations*.dart`.

## Conventions

- **Comments and doc comments are in Russian**, matching the codebase. Public APIs get
  `/// {@template name}` … `/// {@macro name}` blocks, as in the existing widgets and scopes.
- Interfaces are prefixed `I` (`ISettingsRepository`, `ISettingsDao`); implementations are `final class`.
- Widgets are `App*` in `core/widget/`; screens are `*Screen`, tab shells `*Shell`,
  bottom sheets `*Sheet`, route wrappers `*Page` (matters — `replaceInRouteName` derives route names
  from these suffixes).
- Scope accessors are named `<thing>Of` and return `ScopeData<T>`.
- One public class per file, `snake_case` filenames; barrel files (`widget.dart`, `utils.dart`,
  `extension.dart`, `model.dart`) re-export a directory — add new files to the matching barrel.
- Logging goes exclusively through `mainTalker` from `core/utils/logger.dart`. No `print`, no
  `debugPrint`, no second logger package.
- Async: `unawaited(...)` for deliberately un-awaited futures; never swallow an error silently —
  either handle it or pass it to `mainTalker`.
- No `TODO(template):` markers; unfinished work is tracked in `../docs/PLAN.md`.

### Linting

`very_good_analysis` with a strict override list in `analysis_options.yaml`. Escalated to **errors**:
`avoid_dynamic_calls`, `cancel_subscriptions`, `close_sinks`, `always_declare_return_types`,
`avoid_returning_null_for_future`, `avoid_setters_without_getters`. Generated files are excluded from
analysis — which is exactly why stale generated code must be caught by building, not by `analyze`.

Prefer fixing the code over adding `// ignore:`. When an ignore is unavoidable, keep it on the
narrowest scope and add a one-line reason in Russian.
