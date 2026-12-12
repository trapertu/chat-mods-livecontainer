# Chat Mods для LiveContainer

Chat Mods переносит настройки оформления и отдельные функции exteraGram в приложение на основе Telegram-iOS. [Исходники exteraGram](https://github.com/exteraSquad/exteraGram) · [Telegram-iOS](https://github.com/TelegramMessenger/Telegram-iOS)

## Что вошло

- **Настройки → Chat Mods → Чаты.** В списке чатов можно менять углы аватаров, форму кнопки нового сообщения и текст заголовка, включать мини-аватары отправителей и сворачивать поиск в кнопку. Папки поддерживают текст, значки или оба варианта, а также независимые режимы счётчиков. [Скриншоты меню exteraGram](https://4pda.to/forum/index.php?showtopic=1037802)
- **Сообщения и управление.** Доступны значок редактирования, счётчик пересылок, отметка присутствия рядом с аватаром, настройки хвостиков, клавиатуры и упоминаний. Двойное нажатие на входящее и исходящее сообщение настраивается отдельно. Для свайпа можно выбрать одно действие.
- **Оформление и навигация.** Можно менять радиус секций, стиль разделителей и размытия, включать снег, прозрачное стекло в меню и взять акцент из цветных обоев чата. В навигации можно скрыть подписи и отключить свайпы между вкладками приложения. [Настройки в исходниках exteraGram](https://github.com/exteraSquad/exteraGram/tree/b4d852f48f2734a0bee1a74a0939be621612262a/TMessagesProj/src/main/java/com/exteragram/messenger/preferences) · [Скриншоты exteraGram](https://exteragram.app/)
- **Настройки → Chat Mods → Плагины.** Здесь включается встроенная «Статистика текста». После включения зажмите обычное текстовое сообщение, чтобы посчитать слова и символы. Настройка сохраняется, а текст обрабатывается в приложении.
- **Настройки → Ayu.** Переключатели «Сохранять удалённые сообщения» и «Сохранять историю правок» работают отдельно. Поддерживаются текст и подписи полученных обычных сообщений. Оба архива находятся в том же разделе. Правки конкретного сообщения также открываются через долгое нажатие → «История правок». Хранение локальное, отдельно для каждого аккаунта, до 1000 удалений и 1000 предыдущих версий. [Описание истории в AyuGram](https://github.com/AyuGram/AyuGramDocs/blob/main/desktop/saving.md)

## Плагины exteraGram

- **ClearURLs** от [@zwylair](https://t.me/zwylair) очищает ссылки в обычных исходящих сообщениях по списку правил из [оригинального плагина 1.0.6](https://github.com/fan-world-me/extragram_plugins/blob/f9663a7ff23a46d4e9fb6bc6c22ec623e8433f79/plugins/clearURLs.plugin) (GPL-3.0). В iOS-порте сохраняются фрагменты, порядок оставшихся параметров и подписанные ссылки. Версия для iOS берёт правила из исходника при сборке и применяет их локально. Поддержка автоматических обновлений через ZwyLib относится к Android-версии.
- **Log Quote** от [@Vernyak6](https://t.me/Vernyak6) сворачивает черновик в цитату с сохранением форматирования. Зажмите кнопку отправки и выберите «Свернуть черновик в цитату». Через то же меню можно вернуть исходный черновик перед отправкой. Размещение действия адаптировано под iOS. [Оригинальный плагин 1.1](https://github.com/fan-world-me/extragram_plugins/blob/f9663a7ff23a46d4e9fb6bc6c22ec623e8433f79/plugins/log_quote.plugin) (GPL-3.0).
- **FileText** от [@RnPlugins](https://t.me/RnPlugins) отправляет текст черновика файлом `message.txt` в UTF-8. Зажмите кнопку отправки и выберите «Отправить файлом .txt». Пункт доступен там, где можно отправлять файлы. [Оригинальный плагин 1.0.2](https://github.com/fan-world-me/extragram_plugins/blob/f9663a7ff23a46d4e9fb6bc6c22ec623e8433f79/plugins/send_file_text.plugin).
- **TG LinkKit** от [@qzy_moderator](https://t.me/qzy_moderator) добавляет действия с публичной ссылкой, Markdown, упоминанием, ID и QR-кодом. Откройте профиль пользователя или чата и нажмите **Ещё → TG LinkKit**. [Оригинальный плагин 1.3.9](https://github.com/fan-world-me/extragram_plugins/blob/f9663a7ff23a46d4e9fb6bc6c22ec623e8433f79/plugins/tg_linkkit.plugin).
- **Msg2HTML** от [@nokirby](https://t.me/nokirby) сохраняет текст выбранных сообщений с именами отправителей и временем. Для одного сообщения используйте «Сохранить в HTML» в контекстном меню. Для нескольких отметьте сообщения и нажмите «Поделиться → Сохранить в HTML». На iOS экспорт начинается с выбранных сообщений и сохраняет локальный HTML без медиа. [Оригинальный плагин 0.1.0](https://github.com/fan-world-me/extragram_plugins/blob/f9663a7ff23a46d4e9fb6bc6c22ec623e8433f79/plugins/msg2html.plugin).

Положите совместимые файлы `.py` или `.plugin` в папку `plugins/` перед сборкой. Компилятор распознаёт до восьми пунктов `MESSAGE_CONTEXT_MENU` в одном плагине. Поддерживаются выбор ID или текста сообщения, копирование через `copy_to_clipboard` и показ значений из `self.log` и `self.logger.info`. Источник текста может быть `message.messageText` или `message.messageOwner.message`. Можно применять `strip()`, `upper()`, `lower()`, а также обрамлять результат текстом в f-строке. [Меню в SDK exteraGram](https://plugins.exteragram.app/docs/plugin-class)

Поддерживаются текстовые команды из [первого примера SDK](https://plugins.exteragram.app/docs/first-plugin). Включите **Greeting Command** и отправьте `.greet Анна` в обычном чате. Чтобы выбрать другой шаблон, нажмите на строку плагина и откройте **Greeting Template**. В шаблоне используется один `{name}`. Если аргумент команды пуст, приложение показывает подсказку и оставляет черновик.

Действие над выбранным сообщением также может показывать уведомление через `BulletinHelper.show_info`, `show_success` или `show_error`. Поддерживается обёртка `run_on_ui_thread(lambda: ...)` для одного такого действия или копирования. [Уведомления в SDK exteraGram](https://plugins.exteragram.app/docs/bulletin-helper).

Встроенный пример **Copy Message ID** включается в **Настройки → Chat Mods → Плагины**. Простые исходники `.py` и `.plugin` с пунктами меню сообщения можно выбрать напрямую через **Импортировать из «Файлов»**. Для текстовых команд и форм исходника, которые распознаёт только настольный компилятор, сначала подготовьте пакет.

```bash
python3 scripts/compile-extera-plugins.py --package example.plugin example.chatmods-plugin
```

Перенесите файл `.chatmods-plugin` в «Файлы» на iPhone и импортируйте его из меню плагинов. После импорта включите плагин переключателем. Чтобы удалить плагин, нажмите на его название. Повторный импорт с тем же ID обновляет пакет и выключает его до следующего ручного включения. Пакет содержит описания действий для Swift, которые компилятор извлекает из исходника. Плагины с Android-хуками и внешними библиотеками требуют отдельного порта.

## Сборка на GitHub

1. Добавьте содержимое архива в свой репозиторий, включая скрытый каталог `.github`.
2. Откройте **Actions → iOS IPA for LiveContainer → Run workflow** в репозитории. Выберите `test-login` для пробного входа или `registered-app` для сборки со своим приложением Telegram. Workflow загрузит Telegram-iOS на ревизии из `upstream-revision.txt` и применит патчи.
3. После успешного запуска скачайте **Chat-Mods-LiveContainer** из **Artifacts** и извлеките `Chat-Mods-LiveContainer.ipa`.
4. Сохраните IPA в «Файлы» на iPhone. В LiveContainer нажмите **+** и выберите IPA. В режиме JIT-Less приложение подписывается в LiveContainer сертификатом, настроенным через AltStore или SideStore. [Инструкция LiveContainer](https://livecontainer.github.io/docs/installation/standalone)

В обоих режимах используется штатный вход Telegram по номеру и коду. `test-login` берёт данные тестового приложения из исходников Telegram-iOS. Telegram ограничивает их на сервере и разрешает использовать для тестирования. [Документация Telegram](https://core.telegram.org/api/obtaining_api_id)

Для `registered-app` задайте секреты `TELEGRAM_API_ID` и `TELEGRAM_API_HASH` в **Settings → Secrets and variables → Actions**. Используйте данные своего приложения из [my.telegram.org](https://my.telegram.org/apps).

Этот вариант собирается для iPhone (arm64) и хранит базу данных в Application Support. LiveContainer не поддерживает удалённые push-уведомления и расширения запускаемых внутри него приложений. [Ограничения LiveContainer](https://github.com/LiveContainer/LiveContainer#limitations)

Workflow использует GitHub runner `xcode-27` и версию Xcode из `versions.json` Telegram-iOS. Для собственного macOS runner или runner с большим диском задайте его метку переменной репозитория `CHAT_MODS_MACOS_RUNNER`.

## Сборка на Mac

Понадобятся Mac с Apple Silicon, Python 3 и полный Xcode 27.1 с установленным SDK iOS. Версия Xcode зафиксирована в `Telegram-iOS/versions.json`. Если установлено несколько версий, выберите нужную в **Xcode → Settings → Locations → Command Line Tools**. Проверьте выбор командой `xcodebuild -version`. [Требования Xcode](https://developer.apple.com/xcode/system-requirements)

```bash
git clone https://github.com/trapertu/chat-mods-livecontainer.git
cd chat-mods-livecontainer
bash scripts/prepare-source.sh Telegram-iOS && \
  CHAT_MODS_LOGIN_MODE=test-login CHAT_MODS_BAZEL_CACHE_DIR="$HOME/.cache/chat-mods-bazel" \
  bash scripts/build-ipa.sh Telegram-iOS Chat-Mods-LiveContainer.ipa
```

Готовый `Chat-Mods-LiveContainer.ipa` появится в папке репозитория. Перенесите его на iPhone и откройте в LiveContainer. Для повторной компиляции подготовленных исходников запустите только `build-ipa.sh` с теми же переменными. Для нового патча можно подготовить исходники в новой папке и передать её в `build-ipa.sh`. Общий `CHAT_MODS_BAZEL_CACHE_DIR` позволит Bazel повторно использовать результаты сборки.

Для проверки интерфейса откройте «Настройки → Chat Mods → Чаты», включите «Поиск кнопкой в заголовке», нажмите лупу в списке чатов, введите запрос и закройте поиск. Включите обе настройки в «Настройки → Ayu». В обычном чате дождитесь входящего сообщения, отредактируйте его с аккаунта отправителя и проверьте предыдущий текст через долгое нажатие → «История правок». Затем удалите сообщение у всех и проверьте архив удалений после перезапуска приложения.

Патч доступен по GPL-3.0-or-later. Исходные материалы сохраняют свои лицензии. Условия использования имени и значков приведены в [репозитории exteraGram](https://github.com/exteraSquad/exteraGram/blob/main/ADDITIONAL_TERMS.md).
