# Синхронизация устройств

Брэд, 14.12.2026: бесплатная синхронизация через аккаунт Google; заготовка под Apple ID и iCloud, включится после оплаты аккаунта разработчика Apple.

## Как устроено

- Данные лежат в **скрытой папке приложения в Google Drive самого пользователя** (`appDataFolder`, право `drive.appdata`). Сервер Lumen не нужен, платить не нужно; пользователь видит только размер папки в настройках Drive, а Lumen не видит другие его файлы.
- Что синхронизируется: книги (сведения и сами книги целиком: главы, обложка, иллюстрации), место чтения и прослушивания по главам и текущая глава, полки с украшениями, деревом, стеной и группами с табличками, свой вид книг (обложка и корешок, их картинки), минуты чтения по дням (из них цель дня, дни подряд и открытые предметы), разметка книг для музыки по сценам (`moods.<книга>`), настройки из `SyncController.syncedPrefs` (скорость, голос, музыка, громкости, сердечки голосов, вид текста, «Полки / Книги», аватарка вместе с картинкой).
- Озвученные главы (Брэд, 28.12.2026) — отдельно от остального, см. ниже.
- Что нет: сервер голоса и его ключ (ключ только в защищённом хранилище устройства), закладок в приложении пока нет.
- В облаке: `state.gz` — все записи «ключ → значение + время изменения», `book-<id>.gz` — книга целиком, `pic-<имя>` — картинка своей обложки, корешка или аватарка (имя — от её байтов, одна картинка — один файл). Сливается по записям: побеждает более позднее изменение; удалённое остаётся надгробием полгода. Свои изменения устройство находит, сравнивая с состоянием после прошлой синхронизации (`<папка приложения>/sync/<облако>-<аккаунт>.gz`). При первом входе облако главнее: новое устройство не перебивает чужие настройки своими значениями по умолчанию. Минуты чтения (`day/<устройство>/<день>`) и время с каждой книгой (`bday/<устройство>/<книга>/<день>`: читали, слушали, заходы, самый долгий) хранятся по устройствам и складываются; чужие записи устройство переносит как были, а не удаляет.
- Когда: при запуске, при уходе приложения в фон и возвращении, раз в 5 минут и через 15 с после изменений в библиотеке, на полках и в виде книг; кнопка «Синхронизировать» в окне.
- Код: пакет `packages/lumen_sync` (`LibrarySync`, `SyncState`, `DriveRemote`, `GoogleDesktopAuth`, `BookPackage`), в приложении `lib/sync/` (`SyncController`, `CloudAccount`, окно `sync_sheet.dart`, ключи `sync_config.dart`). В профиле: группа «Устройства» → «Синхронизация».
- Вход: на iPhone и Android — системное окно Google (пакет `google_sign_in`), на Mac и Windows — браузер с ответом на `http://127.0.0.1:<порт>` (PKCE). Вход хранится в защищённом хранилище системы.

## Озвученные главы

- Все устройства равны: главы из «Озвучить заранее» уходят в облако с того устройства, где озвучены, любое другое скачивает выбранные книги. Повторно сервер их не озвучивает, часы не тратятся.
- **Отправка** сама, глава за главой, когда озвучена целиком («Сохранять озвучку в облако» в окне «Синхронизация»; уже озвученные раньше просьбы тоже уйдут). Озвученное просто при прослушивании — кнопкой «Сохранить в облако» на экране «Озвучить заранее».
- **Загрузка** — только по просьбе: «Скачать озвучку» в окне книги, «Скачать» на экране глав или нажатие на одну главу. Новые главы этой книги дальше скачиваются сами. Прослушанные главы, скачанные из облака, стираются с устройства («Удалять прослушанные главы»), в облаке остаются.
- Скачанная глава играет как записанная (`Recording`, как в каталоге): сервер и интернет не нужны, и адрес сервера на устройствах может быть разным. Выбран другой голос, который здесь есть, или системный — читает он.
- **Место:** звук 96 кбит/с, около 43 МБ на час, книга на 10 часов — около 420 МБ в Google Drive пользователя (бесплатно 15 ГБ вместе с почтой и фото).
- **Файлы:** `voice-<книга>-<глава>-<номер>.<кусок>` — куски звука до 4 МБ, поэтому обрыв связи не начинает главу сначала; `voice-<книга>-<глава>-<номер>-<байт>-<голос>.idx` — список фраз, пишется последним: без него главы для других не существует. Одна глава — одна озвучка, новая заменяет прежнюю. Брошенные куски убираются через сутки. В `state.gz` об озвучке ничего нет: прошлая версия приложения сочла бы незнакомые записи удалёнными.
- **Когда:** после каждой синхронизации библиотеки, пока приложение живо (открыто или играет). Свёрнутое iPhone и Android будят сами, когда сочтут нужным; закрытое совсем — не докачивает: без окна вход в Google недоступен.
- Книгу удалили — её озвучка уходит из облака и со всех устройств. «Очистить озвучку» — только с этого устройства.
- Код: `VoiceCloud` (`packages/lumen_sync`), `CloudVoice` (`lib/narration/cloud_voice.dart`, список — `cloud_voice.gz` в папке приложения), `CloudVoiceCard`, `CloudVoiceBar`, `NarrationController._voicedRecording`.

## Что нужно сделать Брэду в Google Cloud (один раз)

1. Открыть <https://console.cloud.google.com>, войти своим Google, вверху «Select a project» → «New project», имя `Lumen` → «Create».
2. Меню ☰ → «APIs & Services» → «Library» → найти **Google Drive API** → «Enable».
3. Меню ☰ → «Google Auth Platform» (или «OAuth consent screen») → «Get started»: App name `Lumen`, почта поддержки — своя; Audience — **External**; контактная почта — своя → «Create». В «Branding» заполнить Application home page `https://github.com/BradD06/Lumen`, Privacy policy link `https://github.com/BradD06/Lumen/blob/main/docs/PRIVACY.md`, Authorized domains `github.com` (без них «Publish app» серая); логотип **не загружать**: он включает проверку бренда Google, и пока она идёт, у других людей вход с предупреждениями.
4. Там же «Data access» → «Add or remove scopes» → отметить `.../auth/drive.appdata` (и `openid`, `email`, `profile`) → «Update» → «Save».
5. «Audience» → «Publish app» → «Confirm». Право `drive.appdata` Google считает обычным, проверка не нужна; без этого шага вход слетает каждые 7 дней.
6. «Clients» → «Create client» четыре раза:
   - **Desktop app**, имя `Lumen Desktop` → скопировать Client ID и Client secret (для Mac и Windows);
   - **iOS**, Bundle ID `io.github.bradd06.lumen` → скопировать Client ID;
   - **Web application**, имя `Lumen Android` (ничего больше не заполнять) → скопировать Client ID;
   - **Android**, Package name `io.github.bradd06.lumen`, SHA-1 — из команды ниже. У каждого компьютера свой отладочный ключ, поэтому если Android собирается и на Mac, и на ПК — два клиента Android, по одному на SHA-1. Обычная и `--release` сборки сейчас подписаны одним отладочным ключом.
7. Прислать в чат Client ID всех клиентов (это не секреты, их можно вставить в код). Client secret от Desktop **не присылать в репозиторий**: он кладётся в файл `google_sync.json` (ниже).

SHA-1 для Android (на компьютере, где собирается Android). Файл `debug.keystore` появляется после первого запуска на Android с этого компьютера. `keytool` берётся из Android Studio (отдельно Java ставить не нужно):

```sh
# Mac
"/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin/keytool" -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android | grep SHA1
```

```powershell
# Windows
& "C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe" -list -v -keystore "$env:USERPROFILE\.android\debug.keystore" -alias androiddebugkey -storepass android | findstr SHA1
```

Client ID проекта `Lumen` (Desktop, iOS, Web) уже вписаны в `lib/sync/sync_config.dart` по умолчанию (17.12.2026), поэтому iPhone и Android входят без всяких файлов. Mac и Windows нужен ещё Client secret от Desktop: он лежит в корне проекта в файле `google_sync.json` (он в `.gitignore`, в GitHub не уходит):

```json
{
  "LUMEN_GOOGLE_DESKTOP_SECRET": "GOCSPX-..."
}
```

В этот же файл можно положить `LUMEN_GOOGLE_DESKTOP_ID`, `LUMEN_GOOGLE_IOS_ID`, `LUMEN_GOOGLE_WEB_ID`, чтобы собрать с другим проектом Google Cloud. Запуск на Mac и Windows: `flutter run -d macos --dart-define-from-file=google_sync.json` (или `-d windows`). Без файла приложение работает, а на Mac и Windows кнопка «Войти через Google» серая с подписью «ещё не настроен».

- Файл через GitHub не переносится: он нужен и на Mac (`~/Developer/Lumen`), и на ПК (`C:\dev\Lumen`).
- Hot reload ключи не подхватывает: после изменения файла перезапустить приложение целиком.
- Запуск кнопкой ▶ в VS Code: в `.vscode/launch.json` в конфигурацию Dart добавить `"args": ["--dart-define-from-file=google_sync.json"]`.

Частые ошибки входа: `invalid_client` — неполный Client ID или secret; `redirect_uri_mismatch` — в `LUMEN_GOOGLE_DESKTOP_ID` не клиент «Desktop app»; «Access blocked … verification» или `access_denied` — экран согласия ещё в режиме Testing (шаг 5); на Android «Google не пустил» с кодом 10 — нет клиента Android с SHA-1 этого компьютера или в `LUMEN_GOOGLE_WEB_ID` не Web-клиент; ошибка про Drive API после входа — не включён Drive API (шаг 2). Изменения в Google Cloud начинают действовать через 5–10 минут.

Для iPhone ещё нужен «перевёрнутый» iOS Client ID в `ios/Runner/Info.plist` (`CFBundleURLTypes` → `com.googleusercontent.apps.<номер>`): без него вход на iPhone закрывает приложение. Вписан 17.12.2026; при смене iOS-клиента поменять и его.

## Apple ID и iCloud (выключено)

Заготовка: `AppleAccount` в `lib/sync/cloud_account.dart`, флаг `SyncConfig.appleEnabled = false`. Кнопка «Войти с Apple ID» в окне скрыта, пока вход выключен. Движок (`LibrarySync`) тот же, нужен только свой `SyncRemote`.

Когда будет платный аккаунт разработчика Apple ($99 в год):

1. developer.apple.com → Identifiers → `io.github.bradd06.lumen` → включить **Sign in with Apple** и **iCloud** (CloudKit), создать контейнер `iCloud.io.github.bradd06.lumen`.
2. В Xcode у Runner (iOS и macOS) → Signing & Capabilities → «+ Capability» → Sign in with Apple и iCloud (CloudKit, тот же контейнер).
3. Попросить Claude: пакет `sign_in_with_apple`, `CloudKitRemote` (файлы в приватной базе CloudKit), `SyncConfig.appleEnabled = true`.

iCloud есть только на Mac, iPhone и iPad; на Windows и Android остаётся Google.
