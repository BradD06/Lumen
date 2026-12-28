# Политика конфиденциальности Lumen

Действует с 23 декабря 2026 года.

Lumen — приложение, которое озвучивает книги пользователя. В Lumen нет рекламы и аналитики, данные о вас не продаются. На сервере Lumen хранится только то, что нужно для лимита часов и подписки.

## Что хранится на устройстве

Книги, которые вы добавили, место чтения, полки, настройки и минуты чтения хранятся на вашем устройстве. Ключ сервера голоса хранится только в защищённом хранилище системы (Связка ключей, Keystore, Диспетчер учётных данных).

## Озвучка

Чтобы озвучить книгу, приложение отправляет её текст и название на сервер голоса Lumen (или на ваш собственный, если вы указали его в настройках). Сервер возвращает звук. Запрос проходит через Cloudflare, а звук создаётся на видеокарте, арендованной у RunPod (США); озвученные фразы и имена из текста могут храниться на сервере, чтобы не создавать их заново. Имя, почта и название устройства серверу голоса Lumen не передаются. Если вы просите озвучить книгу заранее на своём сервере, он хранит текст выбранных глав и звук, пока приложение их не заберёт или вы не отмените озвучку.

## Аккаунт Lumen, лимит и подписка

При первом запуске приложение само создаёт безымянный аккаунт. На сервере (Cloudflare) хранятся: случайный номер аккаунта, сколько секунд озвучено за месяц, срок подписки или подарка, номер покупки в App Store или Google Play, введённые подарочные ключи. Вход, номер установки, аккаунт Google, его почта и ваш IP-адрес хранятся только в виде отпечатков, из которых их нельзя прочитать; отпечатки IP-адресов стираются через день. Платёжных данных Lumen не видит: оплату проводит магазин.

Удалить аккаунт: «Профиль» → «Подписка» → «Удалить аккаунт Lumen». Данные стираются сразу. До конца месяца остаётся только отпечаток установки и потраченные секунды, чтобы бесплатные часы не начинались заново.

## Вход через Google и синхронизация

Вход через Google нужен для синхронизации устройств и включается по желанию. Если он выполнен, приложение подтверждает его серверу Lumen, чтобы часы и подписка были общими на ваших устройствах.

- Lumen получает от Google ваш адрес почты, имя, фото профиля и идентификатор аккаунта, чтобы показать, под каким аккаунтом выполнен вход. Фото хранится на устройстве и показывается на кнопке профиля.
- Lumen просит только право `drive.appdata`: доступ к скрытой папке приложения в вашем Google Drive. Lumen не видит и не может читать другие файлы в вашем Drive.
- В эту папку записываются ваши книги, место чтения, полки, минуты чтения, настройки и фото профиля, если вы выбрали своё, чтобы они были одинаковыми на всех ваших устройствах. Данные идут напрямую между вашим устройством и Google, без серверов Lumen.
- Вход хранится в защищённом хранилище системы. Выйти и удалить данные из Drive можно в профиле: «Устройства» → «Синхронизация» → «Удалить данные из облака», или в настройках Google Drive → «Управление приложениями» → Lumen → «Удалить скрытые данные приложения», а доступ отозвать на <https://myaccount.google.com/permissions>.

Использование данных, полученных через API Google, соответствует [Google API Services User Data Policy](https://developers.google.com/terms/api-services-user-data-policy), включая требования Limited Use.

## Контакты

Вопросы о данных: [задача на GitHub](https://github.com/BradD06/Lumen/issues).

---

# Lumen Privacy Policy (English)

Effective December 23, 2026.

Lumen narrates the user's own books. Lumen has no ads and no analytics and does not sell personal data. The Lumen server keeps only what the listening limit and the subscription need.

- **On the device:** your books, reading position, shelves, settings and reading time. The voice server key is kept only in the system's secure storage.
- **Narration:** to narrate a book, the app sends its text and title to the Lumen voice server (or to your own server if you set one) and receives audio back. Requests pass through Cloudflare and audio is generated on a GPU rented from RunPod (USA); narrated phrases and names found in the text may be cached there. Your name, email and device name are not sent to the Lumen voice server.
- **Lumen account:** the app creates an anonymous account on first launch. The server (Cloudflare) stores a random account number, seconds narrated this month, the subscription or gift period, the App Store or Google Play purchase identifier and redeemed gift keys. The login token, installation number, Google account, its email and your IP address are stored only as keyed fingerprints; IP fingerprints are erased after a day. Payments are handled by the store.
- **Deleting the account:** Profile → Subscription → Delete Lumen account (in Russian: «Профиль» → «Подписка» → «Удалить аккаунт Lumen»). Data is erased at once; only the installation fingerprint and the seconds used remain until the end of the month.
- **Google sign-in (optional, for device sync and sharing the subscription between your devices):** Lumen receives your email, name, profile photo (kept on the device and shown on the profile button) and account ID, and requests only the `drive.appdata` scope, which gives access to the app's own hidden folder in your Google Drive, not to your other files. Your books, reading positions, shelves, reading time, settings and the profile photo you picked yourself are stored there so they match across your devices, transferred directly between your device and Google. You can sign out and delete the cloud data in Profile → Devices → Sync, or delete the app's hidden data in Google Drive settings → Manage apps, and revoke access at <https://myaccount.google.com/permissions>.

Lumen's use of information received from Google APIs adheres to the [Google API Services User Data Policy](https://developers.google.com/terms/api-services-user-data-policy), including the Limited Use requirements.

Contact: [GitHub issues](https://github.com/BradD06/Lumen/issues).
