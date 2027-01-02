# Lumen Privacy Policy

Effective January 1, 2027.

Lumen narrates the user's own books. Lumen has no ads and no analytics and does not sell personal data. The Lumen server keeps only what the account, the listening limit and the subscription need.

- **On the device:** your books, reading position, shelves, settings and reading time. The voice server key is kept only in the system's secure storage. If you add the "Continue listening" widget, the current book's title and cover are visible on your home or lock screen. Quote and recap pictures leave the device only when you share them.
- **Book lookup by ISBN:** when you tap "Fill in by number" or scan a barcode, the app sends the book number, and then the title and author found for it, to the open databases [Fantlab](https://fantlab.ru) and [Open Library](https://openlibrary.org) and downloads the book details and cover. The request goes directly from your device, so these sites see your IP address; no name, email or other data is sent. The camera is used only to read the barcode: images are processed on the device, are not saved and are not sent anywhere.
- **Narration:** to narrate a book, the app sends its text and title to the Lumen voice server (or to your own server if you set one) and receives audio back. Requests pass through Cloudflare and audio is generated on a GPU rented from RunPod (USA); narrated phrases and names found in the text may be cached there. When you add a book, a neural network on another GPU we rent from RunPod reads its text once and marks the mood of each scene so the app can pick matching music. That text is not stored on the server; the marks stay in your app. When you first open a book, the voice server reads its whole text and places intonation cues; the cues are kept on the server so they are not placed again, the text is not. Your name, email and device name are not sent to the Lumen voice server. If you ask your own server to narrate a book in advance, it keeps the text of the chosen chapters and the audio until the app collects them or you cancel. If you connect to someone else's voice server with its key, its owner can see your Google name and email, your device name and the text being narrated at that moment.
- **Lumen account:** the app creates an anonymous account on first launch. The server (Cloudflare) stores a random account number, seconds narrated this month, the subscription or gift period, the App Store or Google Play purchase identifier and redeemed gift keys. If you sign in with Google, the server also stores your name and email address, so that the owner of Lumen can find the account to help you, lift the limit or close access for breaking the [terms](TERMS.md). They are not shared with others. The login token, installation number, Google account ID and your IP address are stored only as keyed fingerprints; IP fingerprints are erased after a day. Payments are handled by the store.
- **Deleting the account:** Profile → Subscription → Delete Lumen account (in Russian: «Профиль» → «Подписка» → «Удалить аккаунт Lumen»). Data, including your name and email, is erased at once; only the installation fingerprint and the seconds used remain until the end of the month. If access was closed, the fingerprints of the installation and the Google account also remain, so that the block cannot be bypassed.
- **Google sign-in (optional, for device sync and sharing the subscription between your devices):** Lumen receives your email, name, profile photo (kept on the device and shown on the profile button) and account ID, and requests only the `drive.appdata` scope, which gives access to the app's own hidden folder in your Google Drive, not to your other files. Your books, chapters you narrated in advance (you can turn this off in the Sync window), reading positions, shelves, reading time, settings and the profile photo you picked yourself are stored there so they match across your devices, transferred directly between your device and Google. You can sign out and delete the cloud data in Profile → Devices → Sync, or delete the app's hidden data in Google Drive settings → Manage apps, and revoke access at <https://myaccount.google.com/permissions>.

Lumen's use of information received from Google APIs adheres to the [Google API Services User Data Policy](https://developers.google.com/terms/api-services-user-data-policy), including the Limited Use requirements.

Contact: [GitHub issues](https://github.com/BradD06/Lumen/issues).

---

# Политика конфиденциальности Lumen

Действует с 1 января 2027 года.

Lumen — приложение, которое озвучивает книги пользователя. В Lumen нет рекламы и аналитики, данные о вас не продаются. На сервере Lumen хранится только то, что нужно для аккаунта, лимита часов и подписки.

## Что хранится на устройстве

Книги, которые вы добавили, место чтения, полки, настройки и минуты чтения хранятся на вашем устройстве. Ключ сервера голоса хранится только в защищённом хранилище системы (Связка ключей, Keystore, Диспетчер учётных данных).

Если вы поставили виджет «Продолжить слушать», название и обложка текущей книги видны на рабочем столе или экране блокировки. Картинку с цитатой или итогами приложение никуда не отправляет само: её сохраняете или отправляете вы.

## Поиск книги по ISBN

Когда вы нажимаете «Заполнить по номеру» или сканируете штрихкод, приложение отправляет номер книги, а затем найденные по нему название и автора в открытые базы [Фантлаб](https://fantlab.ru) и [Open Library](https://openlibrary.org) и скачивает оттуда сведения и обложку. Запрос идёт прямо с устройства, поэтому базы видят ваш IP-адрес; имя, почта и другие данные не передаются. Камера нужна только для штрихкода: изображение обрабатывается на устройстве, не сохраняется и никуда не отправляется.

## Озвучка

Чтобы озвучить книгу, приложение отправляет её текст и название на сервер голоса Lumen (или на ваш собственный, если вы указали его в настройках). Сервер возвращает звук. Запрос проходит через Cloudflare, а звук создаётся на видеокарте, арендованной у RunPod (США); озвученные фразы и имена из текста могут храниться на сервере, чтобы не создавать их заново. Когда вы добавляете книгу, её текст один раз читает ещё и нейросеть на такой же арендованной видеокарте: она отмечает настроение сцен, чтобы приложение подобрало музыку. Этот текст на сервере не сохраняется, отметки остаются у вас в приложении. Когда вы впервые открываете книгу, сервер голоса целиком читает её текст и расставляет интонации; пометки об интонациях остаются на сервере, чтобы не расставлять их заново, текст при этом не сохраняется. Имя, почта и название устройства серверу голоса Lumen не передаются. Если вы просите озвучить книгу заранее на своём сервере, он хранит текст выбранных глав и звук, пока приложение их не заберёт или вы не отмените озвучку. Если вы подключены к чужому серверу голоса по его ключу, его владелец видит ваше имя и почту из Google, название устройства и текст, который озвучивается в эту минуту.

## Аккаунт Lumen, лимит и подписка

При первом запуске приложение само создаёт безымянный аккаунт. На сервере (Cloudflare) хранятся: случайный номер аккаунта, сколько секунд озвучено за месяц, срок подписки или подарка, номер покупки в App Store или Google Play, введённые подарочные ключи. Если вы вошли через Google, на сервере хранятся также ваше имя и адрес почты: по ним владелец Lumen находит аккаунт, чтобы помочь, снять лимит или закрыть доступ за нарушение [условий](TERMS.md). Другим людям они не передаются. Вход, номер установки, идентификатор аккаунта Google и ваш IP-адрес хранятся только в виде отпечатков, из которых их нельзя прочитать; отпечатки IP-адресов стираются через день. Платёжных данных Lumen не видит: оплату проводит магазин.

Удалить аккаунт: «Профиль» → «Подписка» → «Удалить аккаунт Lumen». Данные, в том числе имя и почта, стираются сразу. До конца месяца остаётся только отпечаток установки и потраченные секунды, чтобы бесплатные часы не начинались заново. Если доступ был закрыт, остаются и отпечатки установки и аккаунта Google, чтобы блокировку нельзя было обойти.

## Вход через Google и синхронизация

Вход через Google нужен для синхронизации устройств и включается по желанию. Если он выполнен, приложение подтверждает его серверу Lumen, чтобы часы и подписка были общими на ваших устройствах; сервер запоминает имя и почту.

- Lumen получает от Google ваш адрес почты, имя, фото профиля и идентификатор аккаунта, чтобы показать, под каким аккаунтом выполнен вход. Фото хранится на устройстве и показывается на кнопке профиля.
- Lumen просит только право `drive.appdata`: доступ к скрытой папке приложения в вашем Google Drive. Lumen не видит и не может читать другие файлы в вашем Drive.
- В эту папку записываются ваши книги, главы, которые вы озвучили заранее (это можно выключить в окне «Синхронизация»), место чтения, полки, минуты чтения, настройки и фото профиля, если вы выбрали своё, чтобы они были одинаковыми на всех ваших устройствах. Данные идут напрямую между вашим устройством и Google, без серверов Lumen.
- Вход хранится в защищённом хранилище системы. Выйти и удалить данные из Drive можно в профиле: «Устройства» → «Синхронизация» → «Удалить данные из облака», или в настройках Google Drive → «Управление приложениями» → Lumen → «Удалить скрытые данные приложения», а доступ отозвать на <https://myaccount.google.com/permissions>.

Использование данных, полученных через API Google, соответствует [Google API Services User Data Policy](https://developers.google.com/terms/api-services-user-data-policy), включая требования Limited Use.

## Контакты

Вопросы о данных: [задача на GitHub](https://github.com/BradD06/Lumen/issues).
