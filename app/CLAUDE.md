# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

**AI Chat** — Flutter client of a pet-project LLM chat. The Go server in `../server` (SQLite) stores
chats and proxies Gemini; the client loads chats/history over REST and sends questions, receives
tokens and cancels generation over one WebSocket.

The plan, the WebSocket protocol and the roadmap are in `../docs/PLAN.md` (UI decisions —
`../docs/STEP_12_UI.md`); read the relevant section before a step. The protocol is the contract of
both sides: never change a message shape on one side only.

Created from the `flutter_starter` template. **Preserve its architecture**: no GetIt, no Riverpod, no
go_router, no second `Talker`. If a pattern seems wrong, raise it — don't silently replace it.

## Commands

Flutter is pinned via FVM (`.fvmrc`); the global Flutter here is older — prefix with `fvm` (Makefile
targets call plain `flutter`/`dart`, so put `.fvm/flutter_sdk/bin` first in `PATH` for them).

```bash
make config                    # fresh clone: config/*.json (gitignored) from *.example.json
make run                       # development; a flavor + --dart-define-from-file is mandatory:
flutter run --flavor production --dart-define-from-file=config/production.json
cd ../server && cp .env.example .env && make run   # local server, mock LLM
make runner                    # codegen: models, blocs, routes, assets, l10n
make build-android / build-ios / shorebird-android / shorebird-ios
```

**Done means:** `flutter analyze` with no issues (infos included) and `flutter test` green; for platform
config or asset changes also a build
(`flutter build apk --debug --flavor development --dart-define-from-file=config/development.json`).
`dart fix --apply` — only after `--dry-run`, it may rewrite imports across the app.

**Material UI.** Import `package:material_ui` / `cupertino_ui`, never `flutter/material.dart` /
`cupertino.dart`. Pass `appLocalizationsDelegates` (`core/constant/l10n/`) to `localizationsDelegates`,
not the generated `AppLocalizations.localizationsDelegates` (legacy delegates `material_ui` doesn't
see). A dependency that builds legacy `Material`/`Theme` breaks widgets under it with "No Material
widget found" — upgrade it, don't mix.

## Project specifics

**Config.** `config/<flavor>.json` via `--dart-define-from-file`, read only through `Config`:
`API_BASE_URL` (dev `http://localhost:8080/api/`), `WS_URL` (dev `ws://localhost:8080/ws`), `APP_TOKEN`
(dev `dev`, matches `../server/.env.example`; prod is a secret). The real configs are gitignored, the
`*.example.json` are committed — a new key goes into both examples. On Android `Config` swaps
`localhost` for `10.0.2.2`; a real device needs the Mac's LAN IP. Cleartext dev traffic:
`usesCleartextTraffic` in `android/app/src/debug/AndroidManifest.xml`, `NSAllowsLocalNetworking` +
`NSLocalNetworkUsageDescription` on iOS.

**Identity.** No sign-in, no user model (`auth`, `user`, `notification`, Firebase, Drift and
`PaginatedDataBloc` were removed from the template). Every REST request and the WS handshake carry
`Authorization: Bearer <APP_TOKEN>` and `X-Client-Id: <uuid>` (generated on first launch, in
`FlutterSecureStorage`); the server shows only that client's chats. 401 = wrong `APP_TOKEN`
(`UnauthorizedException`), not an expired session. The client never holds an LLM key; no analytics,
crash reporting or other services.

**Domain terms.**

- **Chat** — created on the server by the first message (`chat_created`), never via REST.
  `GET /api/chats`, `GET /api/chats/{id}/messages`, `DELETE /api/chats/{id}`.
- **Message** — `role` `user` | `assistant`; server `status` `complete` | `streaming` | `cancelled` |
  `interrupted` | `error`; the client's `ChatMessage.status` adds `pending` and `failed`.
- **Request id** — client UUID per `user_message`, also the user message's id; ties
  `start`/`token`/`done`/`error` to the request.
- **Generation** — one per connection, a second `user_message` gets `error{busy}`. `cancel{id, keep?}`
  keeps the partial answer as `cancelled`, cut to `keep` code points — what the client had shown,
  even if generation already finished while the answer was still typing out.
- WS events: `ready`, `chat_created`, `start`, `token`, `done`, `error`; error codes `bad_request`,
  `unauthorized`, `not_found`, `busy`, `rate_limited`, `provider_error`, `internal`.

**Chat rules.**

- `core/ws` knows nothing about the protocol: it yields `Map<String, Object?>` and connection statuses.
  Protocol types (`ServerEvent`, `ClientCommand`) live in `packages/client_api`, mapping to domain in
  `feature/chat/data/mappers/`.
- Blocs see neither DTOs nor `WebSocketChannel` — only repository interfaces and domain models.
- Tokens are coalesced in the repository (~40 ms); only the streaming message's widget rebuilds.

## Architecture

**Bootstrap.** `lib/main.dart` → `MainRunner.run()` (`feature/app/logic/runner.dart`): bindings +
preserved native splash, `FlutterError.onError`/`runZonedGuarded` → `mainTalker`,
`TalkerBlocObserver`, `DependenciesStorage.create()` (Dio, secure storage, prefs, `ClientApi`),
`RepositoryStorage`, `runApp(AppRoot)`; a failure → `runApp(AppError)`. Global initialization goes
here, never into `initState`.

### Layer layout

```
lib/src/
  core/            # api, bloc, constant, database, extension, model, router, theme, utils, widget, ws
  feature/<name>/  # bloc/ cubit/ data/{repository,mappers}/ database/ model/ router/ scope/ view/ widget/
```

Features: `app` (bootstrap, routes, tab shell, side menu), `settings` (theme), `chat` (the dialog:
REST history + WS events, `ChatScreen`), `chats` (chat list in the side menu, deletion).

- `core/` never imports `feature/`.
- Across features only `model/`, `data/`, `scope/` — never another feature's `view/` or `bloc/`.
- `chats` may depend on `chat` (listens to `chat_created`, opens chats via `ChatScope`), never the
  reverse; `chat` opens the menu via `AppSideMenu.of(context)` from `core`.
- `app` assembles features and may import their `widget/` (`MainShell` puts `ChatsDrawer` into
  `AppSideMenu`).

### Dependency injection — scopes, not a service locator

```
DependenciesScope → RepositoryScope → AppScope( SettingsScope ) → AppConfiguration
AppConfiguration → MaterialApp.router(builder: KeyboardScope(child))   // one per app
MainWrapperPage  → ChatsScope( ChatScope( AutoRouter ) )               // above the tabs
MainShell        → AppSideMenu(menu: ChatsDrawer(), child: AutoTabsRouter)
```

- `ChatScope`/`ChatsScope` sit above the tabs so the side menu opens a chat in the same `ChatScope`.
- `KeyboardScope` stays single and above the navigator; interactive keyboard dismiss needs
  `Scaffold(resizeToAvoidBottomInset: false)` on every Scaffold up the tree (`MainShell` included).
- `context.dependencies` / `.repository` / `.l10n` / `.theme` / `.textTheme` / `.colorScheme`
  (`core/extension/src/build_context.dart`). New repositories go into `RepositoryStorage`, low-level
  clients into `DependenciesStorage`, both behind `I*` interfaces.
- A feature scope exposes values via `BlocScope`/`CubitScope`, never raw `context.watch`:

```dart
static const BlocScope<SomeEvent, SomeState, SomeBloc> _scope = BlocScope();
static ScopeData<Item?> get itemOf => _scope.select((state) => state.item);
static NullaryScopeMethod get refresh => _scope.nullary((context) => const SomeEvent.refresh());
// usage: SomeScope.itemOf(context, listen: true)
```

### Navigation (Auto Route)

`AppRouter` (`core/router/app_router.dart`), Cupertino transitions,
`replaceInRouteName: 'Screen|Page|Shell|Sheet,Route'` (`ChatScreen` → `ChatRoute`). Tree: `AppRoutes`
(`/`, `AppWrapperPage`) → `MainRoutes` (`MainWrapperPage`) → `MainShell` (`AutoTabsRouter`, one Chat
tab). Each feature owns `<Feature>Routes` with `tabRoutes` / `overlayRoutes`, composed by `MainRoutes`.
A new tab also goes into `MainShell._tabs` and `AppBottomNavBar.items` in the same order (the bar shows
only with >1 tab). `app_router.gr.dart` is generated — rerun `make runner` after touching
`@RoutePage()`/`@AutoRoute`.

### State management (BLoC)

- `core/bloc/DataBloc<T, P>` for one resource; otherwise a plain `Bloc` with freezed event/state in
  `part` files.
- States: freezed sealed `idle / processing / successful / error`, carrying data on every state so the
  UI doesn't flicker. A screen with several independent axes (the chat: history, connection,
  generation) uses one freezed class with fields — see `ChatState` in `../docs/PLAN.md`.
- Concurrency via `bloc_concurrency` transformers; subscriptions cancelled in `close()`;
  `SetStateBlocMixin` for pushing states from an external stream.
- Widget tests: `pumpApp` (`test/helpers/pump_app.dart`, provides `KeyboardScope`), fake chat/chats
  repositories in `test/helpers/`.

### Data layer & error handling

- Repositories return domain models, never DTOs; mapping in `data/mappers/*_api_mapper.dart` as
  extensions on the DTO.
- `AppException` (`core/model/exceptions/`) → `ApiException`, `NetworkException`,
  `UnauthorizedException`, feature exceptions (`ChatException`, `ChatsException`).
- Every REST call goes through `apiCall` (`core/utils/api_call.dart`) wrapped in a private `_call`
  that binds the feature exception — no `try`/`catch` per method:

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

  `apiCall` rethrows `AppException`s, maps `DioException` (network → `NetworkException`, 401 →
  `UnauthorizedException`, server `message` → `fromMessage`, else `fallback`), logs anything else via
  `mainTalker.handle` and rethrows it as `fallback`.
- WebSocket errors don't throw: a server `error` becomes `ChatServerEvent.failed` with a
  `ChatException` (`ws_error_code_api_mapper.dart`). `IChatRepository.send`/`cancel` throw
  `NetworkException` when the socket is down.
- Blocs put the typed exception into the error state; the UI shows `AppException.localized(context)`
  (`core/extension/src/app_exception_localized_ext.dart` — a case per feature exception) via
  `context.showMessage(...)`. Never show a raw `DioException` or `toString()`.

### Storage & API

- No local database: the server is the source of truth, chats aren't cached.
- **SharedPreferences:** typed DAOs only (`TypedPreferencesDao`, see `SettingsDao`) behind `I*Dao`,
  keys namespaced with `Config.prefsNamespace`. `client_id` — `core/utils/client_id_storage.dart`.
- **API client:** `packages/client_api` — Retrofit `ClientApi`, DTOs, WS protocol types; run
  `build_runner` inside that package. `core/api/ApiClient` only configures Dio; `AuthHeadersInterceptor`
  adds the same headers `WsClient` sends in the handshake. REST envelope
  `{"success": true, "data": …}` / `{"success": false, "message": "…"}` → `ApiResponse<T>`.

### Theme, assets, localization

- Colors in `AppPalette`, sizes/paddings/radii in `UIConfig` — never inline. Light theme only.
- `assets/images/.gitkeep` is required (an empty declared dir breaks the build). `assets/icons/` holds
  only used SVGs — delete an icon with its last use. Assets only through Flutter Gen
  (`Assets.icons.home.svg()`), never string paths.
- Native splash sources in `assets/splash/` (`android12.png` 1152×1152, content within the central
  768 px circle); after changing them run `make splash` and revert its whitespace-only reformat of
  `ios/Runner/Info.plist`.
- All UI text through `context.l10n`; ARB in `core/constant/l10n/arb/`, template `app_ru.arb`, the only
  locale `ru`, chat keys prefixed `chat…`. A new locale also needs `CFBundleLocalizations` in
  `Info.plist`.

### Codegen

`build.yaml` restricts builders to globs — **a file outside them is silently not generated**:

- `freezed` → `feature/**/{model,bloc,cubit}/**`, `core/model/models/**`, `core/bloc/**`
- `json_serializable` → `feature/**/model/**`, `core/model/models/**`

Never hand-edit `*.g.dart`, `*.freezed.dart`, `*.gr.dart`, `core/constant/gen/`,
`app_localizations*.dart`. Generated files are excluded from analysis, so stale codegen shows up only
in a build — always rerun `make runner`.

## Conventions

- Comments and doc comments in Russian; public APIs get `/// {@template name}` … `/// {@macro name}`.
- Interfaces `I*`; implementations are `final class`.
- Naming drives route names: widgets `App*` in `core/widget/`, `*Screen`, `*Shell`, `*Sheet`, `*Page`.
- Scope accessors `<thing>Of` returning `ScopeData<T>`.
- One public class per file, `snake_case`; add new files to the directory barrel.
- Logging only through `mainTalker` (`core/utils/logger.dart`) — no `print`/`debugPrint`.
- `unawaited(...)` for deliberate fire-and-forget; never swallow an error — handle it or log it.
- No `TODO(template):` markers; unfinished work lives in `../docs/PLAN.md`.
- Lints: `very_good_analysis` + overrides in `analysis_options.yaml`. Prefer fixing over `// ignore:`;
  an unavoidable ignore is narrow, with a one-line Russian reason above it.
