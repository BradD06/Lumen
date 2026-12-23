# Политика конфиденциальности Lumen

Действует с 17 декабря 2026 года.

Lumen — приложение, которое озвучивает книги пользователя. У Lumen нет своего сервера с аккаунтами, рекламы и аналитики: приложение не собирает и не продаёт данные о вас.

## Что хранится на устройстве

Книги, которые вы добавили, место чтения, полки, настройки и минуты чтения хранятся на вашем устройстве. Ключ сервера голоса хранится только в защищённом хранилище системы (Связка ключей, Keystore, Диспетчер учётных данных).

## Сервер голоса

Чтобы озвучить книгу, приложение отправляет её текст на сервер голоса, адрес которого вы указали в настройках. Сервер возвращает звук. Текст и звук не передаются никому, кроме этого сервера.

## Вход через Google и синхронизация

Вход через Google нужен только для синхронизации устройств и включается по желанию.

- Lumen получает от Google ваш адрес почты, имя, фото профиля и идентификатор аккаунта, чтобы показать, под каким аккаунтом выполнен вход. Фото хранится на устройстве и показывается на кнопке профиля.
- Lumen просит только право `drive.appdata`: доступ к скрытой папке приложения в вашем Google Drive. Lumen не видит и не может читать другие файлы в вашем Drive.
- В эту папку записываются ваши книги, место чтения, полки, минуты чтения, настройки и фото профиля, если вы выбрали своё, чтобы они были одинаковыми на всех ваших устройствах. Данные идут напрямую между вашим устройством и Google, без серверов Lumen.
- Вход хранится в защищённом хранилище системы. Выйти и удалить данные из Drive можно в профиле: «Устройства» → «Синхронизация» → «Удалить данные из облака», или в настройках Google Drive → «Управление приложениями» → Lumen → «Удалить скрытые данные приложения», а доступ отозвать на <https://myaccount.google.com/permissions>.

Использование данных, полученных через API Google, соответствует [Google API Services User Data Policy](https://developers.google.com/terms/api-services-user-data-policy), включая требования Limited Use.

## Контакты

Вопросы о данных: [задача на GitHub](https://github.com/BradD06/Lumen/issues).

---

# Lumen Privacy Policy (English)

Effective December 17, 2026.

Lumen narrates the user's own books. Lumen has no account server, no ads and no analytics, and does not collect or sell personal data.

- **On the device:** your books, reading position, shelves, settings and reading time. The voice server key is kept only in the system's secure storage.
- **Voice server:** to narrate a book, the app sends its text to the voice server address you set in the settings, and receives audio back. Nothing is shared with anyone else.
- **Google sign-in (optional, for device sync):** Lumen receives your email, name, profile photo (kept on the device and shown on the profile button) and account ID, and requests only the `drive.appdata` scope, which gives access to the app's own hidden folder in your Google Drive, not to your other files. Your books, reading positions, shelves, reading time, settings and the profile photo you picked yourself are stored there so they match across your devices, transferred directly between your device and Google. You can sign out and delete the cloud data in Profile → Devices → Sync, or delete the app's hidden data in Google Drive settings → Manage apps, and revoke access at <https://myaccount.google.com/permissions>.

Lumen's use of information received from Google APIs adheres to the [Google API Services User Data Policy](https://developers.google.com/terms/api-services-user-data-policy), including the Limited Use requirements.

Contact: [GitHub issues](https://github.com/BradD06/Lumen/issues).
