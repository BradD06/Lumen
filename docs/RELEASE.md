# Выпуск в App Store и Google Play

## Собрать файлы для магазинов

На Mac в Finder: `~/Developer/Lumen/tool/release` → дважды щёлкнуть **Собрать для магазинов.command**. Перед этим забрать свежий `main` (docs/RUNNING.md). Файлы лягут на рабочий стол в папку «Lumen для магазинов»:

- `Lumen-<версия>-<сборка>.aab` → Google Play Console;
- `Lumen-<версия>-<сборка>.ipa` → App Store Connect через программу **Transporter**.

То же из Терминала: `tool/release/build_stores.sh` (можно добавить `android` или `ios`).

**Ключ Google Play.** Первый запуск создаёт папку `~/LumenKeys` с ключом загрузки и паролем. Её копию надо сохранить отдельно и никому не давать. В репозиторий она не попадает: он публичный. Потерянный ключ загрузки Google заменит по обращению.

**Team ID Apple.** Скрипт спросит его один раз (developer.apple.com/account → Membership details) и сохранит в `ios/Flutter/Team.xcconfig`, тоже вне git.

**Номер сборки** — число изменений в проекте, растёт сам. **Версия** (`1.0.0`) меняется в двух местах: `version` в `pubspec.yaml` и `appVersion` в `lib/app_links.dart`; их сверяет тест.

## Что в проекте сделано под правила магазинов

| Правило | Где |
|---|---|
| Согласие до отправки текста книги нейросети (App Store 5.1.2) | `lib/narration/text_consent.dart`, `NarrationController.asksConsent`; пока согласия нет, сервер голоса не подключён к диктору |
| Удаление данных из облака и отзыв доступа (App Store 5.1.1) | `SyncController.deleteCloud`, `signOut` |
| Нет заглушек «скоро» (App Store 2.1) | кнопка Apple ID скрыта, пока `SyncConfig.appleEnabled = false` |
| Озвучка не попадает в копию iCloud | `ios/Runner/AppDelegate.swift`, `keepPhrasesOutOfBackup` |
| Манифест конфиденциальности iOS | `ios/Runner/PrivacyInfo.xcprivacy`; меняется набор данных — поправить и его, и анкеты в магазинах |
| Поддержка, документы, лицензии, версия в приложении | `lib/screens/about_group.dart`, ссылки в `lib/app_links.dart` |
| Android: целевая версия 36, страницы памяти 16 КБ, подпись | `android/app/build.gradle.kts`, `tool/release/check_16kb.py`, проверяются в CI |

В сборку для App Store нельзя передавать `LUMEN_GIFT_KEYS`: свои ключи, снимающие лимит, запрещены правилом 3.1.1.

## Товары в магазинах

- Подписка: `lumen_monthly`.
- Книга каталога навсегда: разовая покупка (non-consumable) с номером `lumen_book_<id>`, где `<id>` — номер книги из панели сервера, вкладка «Каталог». Пока товара нет, кнопка «Купить навсегда» в приложении не показывается, остаётся подписка.

## После публикации в Google Play

Google подписывает приложение своим ключом, поэтому вход через Google на Android заработает только после того, как SHA-1 из Play Console («Целостность приложения» → «Подписание приложений») добавлен клиентом **Android** в Google Cloud (docs/SYNC.md, шаг 6).
