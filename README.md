# Chat Mods для LiveContainer

Первый этап переноса функций [exteraGram](https://github.com/exteraSquad/exteraGram) на основе [Telegram-iOS](https://github.com/TelegramMessenger/Telegram-iOS). Chat Mods — рабочее название независимого проекта.

## Что вошло

- **Настройки → Оформление → Скрыть хвостики сообщений.** Переключатель сохраняется между запусками. Он управляет хвостиками входящих и исходящих сообщений в режиме с пузырями.
- **Настройки → Оформление → Чаты Chat Mods.** Здесь можно скрыть истории над списком чатов, скрыть предложенный стикер-приветствие в пустых личных чатах и добавить в меню сообщения сведения с ID и временем до секунды.
- **Настройки → Оформление → Плагины Chat Mods.** Здесь включается встроенная «Статистика текста». После включения зажмите обычное текстовое сообщение, чтобы посчитать слова и символы. Настройка сохраняется, а текст обрабатывается в приложении.

## Плагины exteraGram

Положите совместимые файлы `.py` или `.plugin` в папку `plugins/` перед сборкой. Компилятор распознаёт один пункт `MESSAGE_CONTEXT_MENU` с действием над ID выбранного сообщения. Поддерживаются `copy_to_clipboard(str(message.getId()))` и показ ID через простой `self.log`. [Меню в SDK exteraGram](https://plugins.exteragram.app/docs/plugin-class)

Встроенный пример **Copy Message ID** включается в «Плагины Chat Mods». Компилятор читает исходник как синтаксическое дерево и преобразует поддерживаемый обработчик в действие Swift. Общее исполнение Python, Android-хуки и загрузка зависимостей потребуют дополнительных этапов.

## Сборка на GitHub

1. Добавьте содержимое архива в свой репозиторий, включая скрытый каталог `.github`.
2. Откройте **Actions → iOS IPA for LiveContainer → Run workflow** в репозитории. Выберите `test-login` для пробного входа или `registered-app` для сборки со своим приложением Telegram. Workflow загрузит Telegram-iOS на ревизии из `upstream-revision.txt` и применит патчи.
3. После успешного запуска скачайте **Chat-Mods-LiveContainer** из **Artifacts** и извлеките `Chat-Mods-LiveContainer.ipa`.
4. Сохраните IPA в «Файлы» на iPhone. В LiveContainer нажмите **+** и выберите IPA. В режиме JIT-Less приложение подписывается в LiveContainer сертификатом, настроенным через AltStore или SideStore. [Инструкция LiveContainer](https://livecontainer.github.io/docs/installation/standalone)

В обоих режимах используется штатный вход Telegram по номеру и коду. `test-login` берёт данные тестового приложения из исходников Telegram-iOS. Telegram ограничивает их на сервере и разрешает использовать для тестирования. [Документация Telegram](https://core.telegram.org/api/obtaining_api_id)

Для `registered-app` задайте секреты `TELEGRAM_API_ID` и `TELEGRAM_API_HASH` в **Settings → Secrets and variables → Actions**. Используйте данные своего приложения из [my.telegram.org](https://my.telegram.org/apps).

Этот вариант собирается для iPhone (arm64) и хранит базу данных в Application Support. LiveContainer не поддерживает удалённые push-уведомления и расширения запускаемых внутри него приложений. [Ограничения LiveContainer](https://github.com/LiveContainer/LiveContainer#limitations)

Workflow использует GitHub runner `xcode-27` и версию Xcode из `versions.json` Telegram-iOS. Для собственного macOS runner или runner с большим диском задайте его метку переменной репозитория `CHAT_MODS_MACOS_RUNNER`.

## Проверка на Mac

```bash
bash scripts/prepare-source.sh Telegram-iOS
CHAT_MODS_LOGIN_MODE=test-login bash scripts/build-ipa.sh Telegram-iOS Chat-Mods-LiveContainer.ipa
```

Для проверки интерфейса переключите хвостики в «Оформлении», просмотрите образцы входящего и исходящего сообщения и откройте обычный чат. Форма основной части пузыря и положение текста должны сохраняться. Проверьте переключатель в светлой и тёмной темах и после перезапуска приложения. Затем включите и выключите «Статистику текста» и проверьте, что пункт появляется и исчезает в меню сообщения.

Локально проверено применение патча. Сборку IPA нужно подтвердить первым запуском на macOS, а вход и сохранение сессии — первым запуском на iPhone в LiveContainer.

Патч доступен по GPL-3.0-or-later. Исходные материалы сохраняют свои лицензии. Условия использования имени и значков приведены в [репозитории exteraGram](https://github.com/exteraSquad/exteraGram/blob/main/ADDITIONAL_TERMS.md).
