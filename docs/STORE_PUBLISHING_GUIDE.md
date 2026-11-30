# Публикация расширения в Opera Add-ons и Chrome Web Store

Дата: 2026-11-25. Версия пакета: **1.1.6**.

## Коротко о цене

- **Opera Add-ons — бесплатно.** Аккаунт разработчика и публикация не требуют
  оплаты. Проверка ручная, может занять от нескольких дней до недели и больше.
- **Chrome Web Store — 5 USD один раз** за аккаунт разработчика. Это не годовая
  и не пошлинная оплата за каждое расширение; повторно платить не нужно.
  Регистрация: <https://developer.chrome.com/docs/webstore/register>.
- **Microsoft Edge Add-ons — бесплатно.** Для Windows-расширения часто проще,
  чем Opera; можно опубликовать там параллельно.
- Firefox AMO не подходит: другая модель расширений и нет КриптоПро-плагина.

Официальные правила Opera:
<https://help.opera.com/en/extensions/publishing-guidelines/> и
<https://help.opera.com/en/extensions/acceptance-criteria/>.

---

## Что уже подготовлено

| Файл | Для чего |
|---|---|
| `dist/cz-token-ext-store-1.1.6.zip` | Загружать в магазин. Manifest в корне, только рабочие файлы, иконки, без README. |
| `dist/cz-token-ext-1.1.6.zip` | Локальная установка «Загрузить распакованное». |
| `tools/cz-token-ext/icons/` | Иконки 16/32/48/64/128/256/512. |
| `store/web-extension/opera-800x600.png` | Скриншот для Opera. |
| `store/web-extension/opera-promo-300x188.png` | Promotional Image для Opera. |
| `store/web-extension/chrome-1280x800.png` | Скриншот для Chrome. |
| `store/web-extension/promo-440x280.png` | Small promo tile для Chrome (опционально). |
| `docs/STORE_LISTING.md` | Готовые тексты и обоснование разрешений. |
| `docs/privacy-policy.html` | Политика конфиденциальности (локальная копия). |
| <https://telegra.ph/Politika-konfidencialnosti--Token-True-API-dlya-CHZ-11-25> | **Опубликованная политика** — этот URL вставлять в магазины. |
| `THIRD_PARTY_NOTICES.txt` | Уведомления qrcodejs (MIT) и cadesplugin_api.js. |

Политика и инструкции уже опубликованы. Разработчик: «Проект ScannerZnak (сканер кодов
маркировки)», e-mail `sensor.ru+addon@gmail.com`. В поле Support URL указывайте
страницу инструкции по расширению:
`https://telegra.ph/Kak-ustanovit-rasshirenie-Token-True-API-dlya-CHZ-i-poluchit-QR-kod-11-25`.

---

## Opera Add-ons: пошагово

### 0. Что важно знать заранее

- Opera принимает Chromium Manifest V3 ZIP — отдельная сборка не нужна.
- **Расширение работает только на Windows** (нужен КриптоПро CSP и плагин).
  Opera может тестировать на macOS/Linux; там панель покажет «Плагин
  КриптоПро не обнаружен». Это нужно явно написать в описании. Если модератор
  посчитает расширение нерабочим на других ОС, возможен отказ — тогда
  используйте Edge Add-ons/Chrome или добавьте более явное сообщение
  «Windows only» на странице.
- Название не должно выглядеть как официальный продукт ЦРПТ. В пакете уже
  стоит нейтральное **«Токен True API для ЧЗ»**; в описании есть фраза
  «неофициальное расширение».

### 1. Аккаунт

1. Откройте <https://addons.opera.com/developer/>.
2. Войдите через Opera-аккаунт или создайте его (бесплатно).
3. Подтвердите e-mail, если попросит.

### 2. Загрузка пакета

1. Откройте <https://addons.opera.com/developer/upload/>.
2. Загрузите **`dist/cz-token-ext-store-1.1.6.zip`**.
3. Дождитесь разбора manifest. Если ошибка — проверьте, что ZIP содержит
   `manifest.json` в корне, а не вложенную папку.

### 3. Вкладка General

На экране после загрузки пакета:

1. **Name** — `Токен True API для ЧЗ`. Менять можно только до публикации.
2. **Slug** — формируется сам (`token-true-api-dlia-chz`), не трогайте.
3. **Category** — выберите `Productivity` и **нажмите зелёную галочку** справа от
   списка. Без этого категория не сохранится.
4. **Developer / ID** — служебные поля, заполнять не нужно.
5. **I want my extension to be available for auto-publishing** — оставьте
   **выключенным**. Автоматическая модерация не умеет проверять расширение,
   которому нужен КриптоПро и сертификат УКЭП; при ручной проверке модератор
   прочитает пояснение про Windows. Плюс автопубликация будет выкладывать
   будущие версии без просмотра.
6. **Hide the add-on from search results** — оставьте **выключенным**, иначе
   расширение не попадёт в каталог и будет доступно только по прямой ссылке.
7. Нажмите **OK, I get it!**, чтобы закрыть синюю подсказку.
8. **Delete add-on** — не нажимать.

### 4. Вкладка Versions

Там уже есть загруженная версия `1.1.6`. **Щёлкните по строке версии** — откроется
редактор метаданных. Заполняйте и сохраняйте каждое поле галочкой.

**General (метаданные версии):**

- **Service website URL** — **оставьте пустым**. Это сайт сервиса, с которым
  связано расширение (для нас — `markirovka.crpt.ru`, но он не наш). Политику
  сюда не вставлять: поле не для этого.
- **Extension support page URL** — страница инструкции:
  `https://telegra.ph/Kak-ustanovit-rasshirenie-Token-True-API-dlya-CHZ-i-poluchit-QR-kod-11-25`.
- **Extension source code URL (public)** — только если исходники реально
  выложены публично.
- **Extension source code URL (required only for Opera moderators)** — пока
  пусто. Наш код не минифицирован; `qrcode.min.js` — сторонняя библиотека,
  указанная в `THIRD_PARTY_NOTICES.txt`. Если модератор попросит — выложить код
  и прислать ссылку в Conversation.
- **Build instructions** — пусто (сборка не требуется, пакет готовый).
- **License URL** — пусто.
- **Full license text** — вставить текст MIT (ниже).
- **Privacy policy URL** —
  `https://telegra.ph/Politika-konfidencialnosti--Token-True-API-dlya-CHZ-11-25`
- **Full privacy policy text** — можно оставить пустым: достаточно URL.
- **Информация для модератора (reviewer notes)** — если такого поля нет,
  напишите это в Conversation после отправки. Готовый текст:

```
Расширение работает только на Windows и требует:
- КриптоПро CSP 5.0 R2 или новее;
- КриптоПро ЭЦП Browser Plug-in;
- действующий сертификат УКЭП с ключом в хранилище "Личное".

Без плагина и сертификата панель показывает сообщение "Плагин КриптоПро не
обнаружен" — это ожидаемое поведение, а не ошибка. Проверить без сертификата
невозможно: токен выпускает сервер Честного ЗНАКа только по подписи УКЭП.

Как проверить с сертификатом:
1. Установить расширение в Opera на Windows.
2. Открыть https://markirovka.crpt.ru и нажать иконку расширения.
3. В правом верхнем углу страницы появится панель со списком сертификатов.
4. Выбрать сертификат, нажать "Получить токен", подтвердить ключ и PIN.
5. Появится QR-код токена.

Удалённого кода нет: все JS-файлы входят в пакет. Сеть — только запросы
auth/key и simpleSignIn к https://markirovka.crpt.ru. Разрешения: scripting и
host https://markirovka.crpt.ru/*. Сторонние библиотеки: qrcodejs (MIT),
официальный cadesplugin_api.js КриптоПро; уведомления в THIRD_PARTY_NOTICES.txt.
```

Текст MIT для поля **Full license text**:

```
MIT License

Copyright (c) 2026 Проект ScannerZnak

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```


**Media:**

- **Screenshot** — `store/web-extension/opera-800x600.png`. Opera рекомендует
  612×408 и допускает максимум 800×600; панель целиком помещается только в
  800×600. Если форма потребует 1280×800 — загрузите
  `store/web-extension/chrome-1280x800.png`.
- **Icon 64×64** — `tools/cz-token-ext/icons/icon64.png`.

**Translations (русский):**

- Вкладка может называться **English (en)** — это базовый (единственный) язык
  карточки. Если других переводов нет, этот текст показывается всем, поэтому
  русский текст здесь допустим. Если в панели есть добавление языка — создайте
  `Русский` и продублируйте текст, а в English оставьте короткую английскую
  версию или пусто.
- **Summary:** `Получает временный токен True API по ЭЦП и показывает QR-код для сканера.`
- **Description:** полный текст из `docs/STORE_LISTING.md`.
- **Changelog:** `1.1.6 — первый публичный выпуск.`

После заполнения вернитесь на **General** и нажмите **Submit Changes** —
начнётся проверка.

### 5. Вкладка Promotional Image

Необязательно, но улучшает карточку: загрузите
`store/web-extension/opera-promo-300x188.png` (300×188).

### 6. Отправка на проверку

1. Нажмите **Submit / Publish** (кнопка может называться «Submit for review»).
2. Проверка ручная: обычно несколько дней, иногда до недели и больше.
3. Статус смотрите в личном кабинете; на e-mail придут уведомления. Вопросы
   модератора приходят во вкладку **Conversation**.
4. Если отказ — в кабинете будет причина. Исправьте, поднимите версию
   (`manifest.json` → `version`), соберите ZIP заново и нажмите **Upgrade**.

**Если Conversation отвечает `too late`.** Сообщение в Conversation принимается
только пока версия не отправлена (в списке версий висит
«Some changes not submitted for moderation»). После **Submit changes** ветка
закрывается до ответа модератора — написать первым уже нельзя. Тогда:
дождитесь вопроса или отказа, исправьте замечания в новой версии и отправьте
сообщение **до** нажатия Submit. Если же плашка ещё висит, а панель пишет
`too late` — это устаревшая сессия: выйдите и войдите в Opera-аккаунт,
обновите страницу через Ctrl+F5 (или откройте панель в другом браузере).

### 7. После публикации

- Появится публичная страница расширения — её можно давать пользователям.
- Обновление: измените код, поднимите версию, соберите новый
  `cz-token-ext-store-<version>.zip`, загрузите через **Upgrade**, дождитесь
  проверки.
- Не меняйте имя/иконку без необходимости: это тоже проходит модерацию.

### Частые причины отказа Opera

- Название/иконка выглядят как официальный продукт ЧЗ или другого бренда.
- В ZIP остались неиспользуемые файлы (поэтому магазинный ZIP собирается
  отдельным скриптом без README).
- Лишние разрешения (у нас только `scripting` + один host).
- Внешний JavaScript (у нас всё локально).
- Минифицированный сторонний код без указания источника (у нас
  `qrcode.min.js` из cdnjs и официальный `cadesplugin_api.js`; см. notices).
- Неработоспособность на macOS/Linux (см. предупреждение выше).
- Скриншоты плохого качества или с чужими расширениями.
- Нет политики конфиденциальности/непонятно, куда уходят данные.

---

## Chrome Web Store: пошагово

### 1. Аккаунт и оплата

1. Откройте <https://chrome.google.com/webstore/devconsole>.
2. Войдите в Google-аккаунт.
3. Зарегистрируйтесь как разработчик и оплатите **5 USD один раз**.
   Это разовая плата за аккаунт, не за каждое расширение.
4. Подтвердите e-mail и включите двухфакторную аутентификацию, если попросит.

### 2. Создание карточки

1. Нажмите **New item** / **Добавить расширение**.
2. Загрузите **`dist/cz-token-ext-store-1.1.6.zip`**.
3. Заполните:
   - Name: `Токен True API для ЧЗ`
   - Short description: из `STORE_LISTING.md` (до 132 символов)
   - Detailed description: полный текст
   - Category: Productivity
   - Language: Russian
   - Screenshots: `store/web-extension/chrome-1280x800.png` (1280×800)
   - Icon 128×128: из `icons/icon128.png`
   - Homepage/Support: страница инструкции
     `https://telegra.ph/Kak-ustanovit-rasshirenie-Token-True-API-dlya-CHZ-i-poluchit-QR-kod-11-25`
4. **Privacy practices**:
   - отметьте обработку **Authentication information** (токен);
   - укажите, что данные не продаются, не используются для рекламы и не
     передаются разработчику;
   - вставьте ссылку:
     `https://telegra.ph/Politika-konfidencialnosti--Token-True-API-dlya-CHZ-11-25`
5. **Permissions justification**:
   - `scripting` — внедрение панели только на `markirovka.crpt.ru` для доступа
     к КриптоПро-плагину и штатным методам True API;
   - host permission — только `https://markirovka.crpt.ru/*`.
6. Включите видимость **Public** и отправьте на проверку.

### 3. Проверка

- Обычно 1–3 рабочих дня; у нового аккаунта может быть дольше.
- Если отказ — исправьте, поднимите версию и загрузите новый ZIP.
- После публикации ссылку можно давать пользователям; обновления — через
  **Package → Upload new package**.

---

## Важное ограничение: только Windows

Расширение подписывает строку через **КриптоПро ЭЦП Browser Plug-in**, который
нужен для УКЭП. На macOS и Linux этого плагина нет, поэтому получить токен там
нельзя. Расширение не ломает браузер: оно показывает сообщение об отсутствии
плагина, но функцию не выполняет.

Что делать:
- явно указать «Windows + КриптоПро CSP» в первом абзаце описания (уже есть);
- при отказе Opera из-за кросс-платформенности попробовать **Edge Add-ons**
  (бесплатно, Windows-ориентирован) или Chrome;
- не обещать работу на macOS/Linux.

---

## Чек-лист перед отправкой

- [ ] `dist/cz-token-ext-store-1.1.6.zip` собран заново после последних правок.
- [ ] В ZIP есть `manifest.json` в корне, `icons/`, нет README/DESCRIPTION.
- [ ] Версия в manifest совпадает с версией в имени ZIP.
- [ ] Иконки 16/32/48/128 на месте, стиль одинаковый.
- [ ] Скриншоты 800×600 (Opera) и 1280×800 (Chrome), без чужих расширений.
- [x] Политика конфиденциальности опубликована на HTTPS:
  <https://telegra.ph/Politika-konfidencialnosti--Token-True-API-dlya-CHZ-11-25>
- [ ] В описании есть «неофициальное» и «Windows only».
- [ ] В разрешениях только `scripting` и `markirovka.crpt.ru`.
- [ ] Проверена локальная установка свежего ZIP.
- [ ] Проверены: выбор сертификата, кэш по сертификату, QR, PIN, ошибка 403.

## Сборка пакета

```powershell
# Магазинный ZIP (без README, с иконками и notices)
pwsh tools/pack-cz-token-ext-store.ps1

# Локальный ZIP + CRX
pwsh tools/pack-cz-token-ext.ps1 -Crx
```
