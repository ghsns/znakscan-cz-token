# Токен True API «Честного ЗНАКа» без 1С

Локальное расширение браузера: по клику на иконку открывает личный кабинет
`markirovka.crpt.ru`, подписывает случайную строку вашей УКЭП через
**КриптоПро ЭЦП Browser Plug-in** и показывает готовый токен True API в виде
QR-кода и текста.

1С не нужна. Токен никуда не отправляется, кроме двух штатных запросов ЦРПТ.
Никаких `.exe`, установщиков и сторонних сервисов.

Краткое описание для пользователя (что даёт токен и что — нет):
[`DESCRIPTION.md`](DESCRIPTION.md).

Альтернатива без браузера — PowerShell-скрипт с `csptest.exe` (в репозитории,
в ZIP расширения не входит): [`tools/cz-token-ps`](../cz-token-ps/README.md).

---

## Требования

- Windows, браузер на Chromium **111+**: Chrome, Edge, Яндекс Браузер,
  Chromium-GOST.
- Установленный **КриптоПро CSP** и **КриптоПро ЭЦП Browser Plug-in**
  (тот же, через который вы входите в ЛК Честного ЗНАКа).
- Сертификат УКЭП с закрытым ключом в хранилище **«Личное» (текущий
  пользователь)**. Носитель (Рутокен, JaCarta и т.п.) подключён.
- Интернет.

---

## Установка

1. Скопируйте папку `tools/cz-token-ext` в постоянное место, например:

   ```powershell
   Copy-Item -Recurse "D:\Neuro\ScannerZnak\tools\cz-token-ext" "$env:USERPROFILE\cz-token-ext"
   ```

   Не кладите расширение в корень `C:\` — обычный пользователь часто не может
   создать там папку.

2. Откройте страницу расширений:

   - Chrome / Chromium-GOST: `chrome://extensions`
   - Edge: `edge://extensions`
   - Яндекс Браузер: `browser://extensions`

3. Включите **«Режим разработчика»**.

4. Нажмите **«Загрузить распакованное расширение»** и выберите папку
   `cz-token-ext` (ту, внутри которой лежит `manifest.json`).

5. Закрепите расширение «Токен Честный ЗНАК (True API)» на панели браузера.

При первом запуске браузер может показать предупреждение о расширении в режиме
разработчика — это нормально для локально собранного расширения.
Расширение не запрашивает доступ к истории браузера: разрешение на вкладки
ограничено только доменом `markirovka.crpt.ru`.

---

## Распространение одним файлом

Готовые сборки лежат в `dist/`:

- **`cz-token-ext-1.1.6.zip`** — рекомендуемый вариант. Получатель распаковывает
  архив, внутри папка `cz-token-ext`, и загружает её через «Загрузить
  распакованное расширение». Работает в Chrome, Edge, Яндекс Браузере и
  Chromium-GOST.
- **`cz-token-ext-store-1.1.6.zip`** — пакет для загрузки в Opera Add-ons /
  Chrome Web Store: manifest в корне, иконки, только рабочие файлы.
- **`cz-token-ext-1.1.6.crx`** — настоящий однофайловый пакет. Но Chrome и Edge
  stable **не устанавливают самоподписанные CRX**: подходит для Chromium-GOST
  или окружений, где политика `ExtensionInstallSources` разрешает установку.
  Для обычного Chrome/Edge используйте ZIP.

Пересобрать:

```powershell
# только ZIP
pwsh tools/pack-cz-token-ext.ps1

# ZIP + CRX
pwsh tools/pack-cz-token-ext.ps1 -Crx
```

При сборке CRX создаётся приватный ключ `tools/cz-token-ext.pem`. Он нужен,
чтобы ID расширения не менялся между версиями. **Никому его не передавайте** —
в архив он не попадает. Если ключ потерян, следующий CRX получит новый ID, и
расширение придётся устанавливать заново.

CRX не обновляется автоматически: новую версию нужно поставить поверх старой
(при том же ключе браузер считает это обновлением).

---

## Как получить токен

1. Подключите носитель с ЭЦП.
2. Нажмите на иконку расширения. Откроется (или найдётся уже открытая) вкладка
   `markirovka.crpt.ru` с панелью в правом верхнем углу.
3. Выберите сертификат. Если для него уже есть действующий токен, QR
   появится сразу. Если токена нет или срок истёк — нажмите
   **«Получить токен»**.
4. Подтвердите доступ к ключу в окне КриптоПро и введите ПИН-код, если он есть.
5. Наведите камеру телефона-сканера на QR-код. Если QR плотный, нажмите на
   него — откроется крупный код на весь экран. Если токен разбит на части,
   панель показывает их по очереди каждые 2,5 секунды — сканируйте все части.

Кэш ведётся **отдельно для каждого сертификата**. При выборе сертификата
панель проверяет его токен: если срок не истёк, QR показывается без нового
запроса и без ПИН. Если записи нет или срок истёк — нужно получить новый токен.
Кнопка **«Получить новый токен»** принудительно обновляет токен для выбранного
сертификата.

---

## Настройки в панели

- **ИНН организации** — заполняйте только если подписываете не ЭЦП
  руководителя/ИП, а ЭЦП сотрудника по МЧД. В обычном случае оставьте пустым.
- **QR-код и длина токена.** UUID-токен запрашивается всегда (`unitedToken:
  true`). Если сервер вернул UUID (`uuidToken`) — в QR идёт он, 36 символов.
  Если сервер вернул JWT — он **всегда** сжимается в формат `CZJ1` (см. ниже).
  Если сжатый токен не помещается в один QR, он автоматически делится на части
  `CZJ2` и показывается в цикле.

---

## ИНН и МЧД

**МЧД** — машиночитаемая доверенность: электронная доверенность, которой
организация уполномочивает сотрудника действовать от её имени. Сотрудник
подписывает своей личной ЭЦП, а МЧД подтверждает его полномочия.

Поле **«ИНН организации»** нужно только в этой схеме:

- сертификат выдан **физическому лицу** (сотруднику), и по нему нельзя
  определить организацию;
- в поле `inn` запроса `simpleSignIn` нужно явно указать ИНН организации, от
  имени которой действует сотрудник.

Когда поле **не нужно**:

- сертификат выдан **руководителю или ИП** — организация/ИП определяются по
  самому сертификату;
- сертификат выдан **юридическому лицу** (в Subject есть `O=` и ИНН
  организации).

Важно: одно поле ИНН не создаёт доверенность. МЧД должна быть оформлена и
зарегистрирована, сотрудник — добавлен в ЛК Честного ЗНАКа. Если МЧД нет,
заполнение ИНН не поможет — сервер вернёт ошибку.

Если не уверены — оставьте поле пустым. При ошибке вида «не найден участник»,
«укажите ИНН» или «нет полномочий» заполните ИНН и повторите.

---

## Как это работает

```
GET  /api/v3/true-api/auth/key          → { uuid, data }
     data подписывается УКЭП (CAdES-BES, присоединённая подпись, Base64)
POST /api/v3/true-api/auth/simpleSignIn → { token, expireDate? }
```

Подпись формируется так же, как это делает сам личный кабинет Честного ЗНАКа:
строка `data` кодируется в Base64, плагин декодирует её и подписывает исходные
байты; результат — присоединённая подпись CAdES-BES с цепочкой сертификатов.

Срок действия берётся из `expireDate` ответа, из поля `exp` JWT или, если
сервер ничего не сообщил, считается как 10 часов.

Токены сохраняются в `localStorage` страницы `markirovka.crpt.ru` **отдельно
для каждого сертификата** (по отпечатку): `cz_true_api_tokens_v3`.
При выборе сертификата панель проверяет кэш именно для него: если токен ещё
действует, QR показывается без нового запроса и без ПИН; если записи нет или
срок истёк — нужно нажать «Получить токен». Просроченная запись удаляется
автоматически. Старый одиночный `cz_true_api_token_v2` переносится в новый
кэш при первом открытии.

---

## Сжатый и составной QR (CZJ1/CZJ2)

JWT — это три base64url-части. Если положить его в QR как есть, часто не хватает
ёмкости (QR версии 40/L — 2953 байта). Панель собирает компактный контейнер:

```
"CZJ1"          4 байта
uint16 BE       длина header, байт
header          JSON-байты первой части JWT (base64url уже декодирован)
uint32 BE       длина payload, байт
payload         JSON-байты второй части JWT
signature       оставшиеся байты третьей части
```

Контейнер сжимается **gzip**, кодируется **base64url без padding** и получает
префикс:

```
CZJ1:<base64url(gzip(контейнер))>
```

Если сжатый payload не помещается в один QR, он режется на части:

```
CZJ2:Z:<i>/<n>:<chunk>   — части base64url(gzip(...)); собрать → "CZJ1:" + chunks
CZJ2:R:<i>/<n>:<chunk>   — части сырого JWT; собрать → сам JWT
```

- `i` — номер части с 1, `n` — всего частей.
- Части `Z` склеиваются в base64url-тело, к нему добавляется `CZJ1:`, затем
  выполняется обычная распаковка.
- Части `R` склеиваются в исходный JWT без распаковки.
- Панель показывает части по очереди каждые **2,5 секунды** и пишет
  «Часть 1 из 2». Цикл повторяется, пока панель открыта.
- Нажмите на QR — откроется крупный код на весь экран; для составного QR он
  тоже переключает части.

Декодирование возвращает исходный JWT байт-в-байт. Важно: в QR лежит **не**
обычный JWT. Приложение-сканер должно уметь `CZJ1` и `CZJ2`. UUID-токен
запрашивается автоматически и в сжатии не нуждается.

### Декодер, Kotlin (Android, minSdk 26)

```kotlin
import java.io.ByteArrayInputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.Base64
import java.util.zip.GZIPInputStream

object CzQrCodec {
    private const val PREFIX = "CZJ1:"
    private val FRAME = Regex("^CZJ2:([ZR]):(\\d+)/(\\d+):(.*)$")

    fun decode(qr: String): String {
        if (!qr.startsWith(PREFIX)) return qr
        val compressed = Base64.getUrlDecoder().decode(qr.substring(PREFIX.length))
        val raw = GZIPInputStream(ByteArrayInputStream(compressed)).use { it.readBytes() }
        require(raw.size >= 10 && String(raw, 0, 4, Charsets.US_ASCII) == "CZJ1") {
            "Неверный контейнер CZJ1"
        }
        val buf = ByteBuffer.wrap(raw).order(ByteOrder.BIG_ENDIAN)
        buf.position(4)
        val header = ByteArray(buf.short.toInt() and 0xFFFF)
        buf.get(header)
        val payload = ByteArray(buf.int)
        buf.get(payload)
        val signature = ByteArray(buf.remaining())
        buf.get(signature)
        val enc = Base64.getUrlEncoder().withoutPadding()
        return listOf(header, payload, signature).joinToString(".") { enc.encodeToString(it) }
    }

    fun decodeFrames(frames: List<String>): String {
        val parsed = frames.map { FRAME.find(it) }
        if (parsed.any { it == null }) {
            require(frames.size == 1) { "Это не набор частей CZJ2" }
            return decode(frames[0])
        }
        val mode = parsed.first()!!.groupValues[1]
        val total = parsed.first()!!.groupValues[3].toInt()
        val chunks = HashMap<Int, String>()
        for (match in parsed) {
            val g = match!!.groupValues
            require(g[1] == mode && g[3].toInt() == total) { "Разные наборы CZJ2" }
            chunks[g[2].toInt()] = g[4]
        }
        require(chunks.size == total) { "Не хватает частей CZJ2" }
        val body = (1..total).joinToString("") { chunks[it] ?: error("нет части $it") }
        return if (mode == "Z") decode("CZJ1:$body") else body
    }
}
```

### Декодер, JavaScript

```js
async function decodeCzToken(qr) {
  if (!qr.startsWith("CZJ1:")) return qr;
  const b64 = qr.slice(5).replace(/-/g, "+").replace(/_/g, "/");
  const bin = Uint8Array.from(
    atob(b64 + "=".repeat((4 - (b64.length % 4)) % 4)),
    (c) => c.charCodeAt(0)
  );
  const raw = new Uint8Array(
    await new Response(
      new Blob([bin]).stream().pipeThrough(new DecompressionStream("gzip"))
    ).arrayBuffer()
  );
  const view = new DataView(raw.buffer, raw.byteOffset, raw.byteLength);
  if (String.fromCharCode(...raw.slice(0, 4)) !== "CZJ1") throw new Error("bad CZJ1");
  let off = 4;
  const hLen = view.getUint16(off, false); off += 2;
  const header = raw.slice(off, off + hLen); off += hLen;
  const pLen = view.getUint32(off, false); off += 4;
  const payload = raw.slice(off, off + pLen); off += pLen;
  const signature = raw.slice(off);
  const enc = (b) =>
    btoa(String.fromCharCode(...b)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
  return [header, payload, signature].map(enc).join(".");
}

async function decodeCzFrames(frames) {
  const re = /^CZJ2:([ZR]):(\d+)\/(\d+):(.*)$/;
  const parsed = frames.map((f) => re.exec(f));
  if (parsed.some((m) => !m)) {
    if (frames.length !== 1) throw new Error("not a CZJ2 set");
    return decodeCzToken(frames[0]);
  }
  const mode = parsed[0][1];
  const total = Number(parsed[0][3]);
  const chunks = new Map();
  for (const m of parsed) {
    if (m[1] !== mode || Number(m[3]) !== total) throw new Error("mixed CZJ2");
    chunks.set(Number(m[2]), m[4]);
  }
  if (chunks.size !== total) throw new Error("missing CZJ2 parts");
  const body = Array.from({ length: total }, (_, i) => chunks.get(i + 1)).join("");
  return mode === "Z" ? decodeCzToken("CZJ1:" + body) : body;
}
```

### Декодер, Python

```python
import base64, gzip, re

FRAME = re.compile(r"^CZJ2:([ZR]):(\d+)/(\d+):(.*)$")

def decode_cz(payload: str) -> str:
    if not payload.startswith("CZJ1:"):
        return payload
    b64 = payload[5:]
    raw = gzip.decompress(base64.urlsafe_b64decode(b64 + "=" * (-len(b64) % 4)))
    assert raw[:4] == b"CZJ1"
    off = 4
    hlen = int.from_bytes(raw[off:off + 2], "big"); off += 2
    header = raw[off:off + hlen]; off += hlen
    plen = int.from_bytes(raw[off:off + 4], "big"); off += 4
    body = raw[off:off + plen]; off += plen
    sig = raw[off:]
    enc = lambda b: base64.urlsafe_b64encode(b).rstrip(b"=").decode()
    return ".".join(enc(x) for x in (header, body, sig))

def decode_cz_frames(frames: list[str]) -> str:
    parsed = [FRAME.match(f) for f in frames]
    if any(p is None for p in parsed):
        if len(frames) != 1:
            raise ValueError("not a CZJ2 set")
        return decode_cz(frames[0])
    mode = parsed[0].group(1)
    total = int(parsed[0].group(3))
    chunks = {}
    for p in parsed:
        if p.group(1) != mode or int(p.group(3)) != total:
            raise ValueError("mixed CZJ2")
        chunks[int(p.group(2))] = p.group(4)
    if len(chunks) != total:
        raise ValueError("missing CZJ2 parts")
    body = "".join(chunks[i] for i in range(1, total + 1))
    return decode_cz("CZJ1:" + body) if mode == "Z" else body
```

---

## Если что-то не работает

| Симптом | Что делать |
|---|---|
| «Плагин КриптоПро не отвечает: Плагин недоступен» | Проверьте, что установлен **КриптоПро ЭЦП Browser Plug-in** (не только CSP), перезапустите браузер. В ЛК Честного ЗНАКа вход по ЭЦП должен работать. |
| «Действующие сертификаты с ключом не найдены» | Подключите носитель, проверьте, что сертификат виден в «Инструментах КриптоПро» → «Сертификаты» в хранилище «Личное». Нажмите ↻. |
| Ошибка «Нет доступа к закрытому ключу» | Неверный ПИН или отменён ввод. Повторите, проверьте, что носитель не заблокирован. |
| `Ошибка: Подпись невалидна. Код ошибки: 2` (HTTP 403) | Сервер не принял подпись. Проверьте, что выбран правильный сертификат, системное время верное, плагин обновлён. Если ошибка повторяется — сравните с входом в ЛК. |
| `Ошибка: ...` с текстом от ЦРПТ | Текст приходит от True API. Частые причины: сертификат другой организации, нужен ИНН/МЧД, истекла строка авторизации (повторите). |
| Панель не появилась | Нажмите иконку ещё раз. Если вкладка `markirovka.crpt.ru` успела перейти на другую страницу — повторите. |
| Расширение не загружается | Проверьте, что в папке есть `manifest.json` (не `manifest.json.txt`), и что браузер 111+. |
| «Режим разработчика» запрещён | Корпоративная политика браузера. Нужен другой браузер/профиль или согласование с ИТ. |
| QR не читается телефоном | Увеличьте масштаб страницы до 100–125 %, нажмите на QR, чтобы открыть крупный код, поднесите телефон ближе, протрите экран. |
| На QR написано «Часть 1 из 2» | Токен не поместился в один QR. Части меняются каждые 2,5 секунды; сканер должен собрать все части. |
| «QR не построен» | Не удалось сжать или разбить токен (например, очень большой JWT). В сообщении будет кнопка копирования токена. |

---

## Безопасность

- Токен — это временный пароль к данным вашей организации в ГИС МТ. Не
  показывайте QR на демонстрации экрана и не пересылайте токен в чаты.
- Не устанавливайте расширение из чужих сборок: оно имеет доступ к странице
  `markirovka.crpt.ru` и умеет запускать там скрипты.
- Расширение не хранит и не передаёт закрытый ключ. Ключ остаётся в
  КриптоПро/носителе; плагин только формирует подпись.
- Токен хранится в браузере до истечения срока или до нажатия «Удалить
  сохранённый токен».

---

## Ограничения

- Нет автоматического обновления: True API не даёт продлевать токен, каждый новый — новая
  подпись УКЭП. Поэтому раз в 10 часов нужно нажать кнопку.
- QR содержит либо сам токен (UUID или короткий JWT), либо `CZJ1:...` для
  длинного JWT. Приложение-сканер должно уметь принимать токен из QR/буфера
  обмена и распаковывать `CZJ1`. В Android-приложении этого репозитория поля
  для токена пока нет — это следующий шаг интеграции.
- Токен привязан к организации сертификата. Если организаций несколько —
  выбирайте нужный сертификат.
- Расширение — временный мост для сценария «ЭЦП на ПК, сканер на телефоне».
  Для продуктового режима токен лучше держать на бэкенде и не отдавать на
  телефон (см. `docs/ARCHITECTURE.md`).
- Компоненты: `cadesplugin_api.js` — официальный файл КриптоПро;
  `qrcode.min.js` — qrcodejs 1.0.0 (cdnjs). Оба лежат локально.

---

## Файлы

| Файл | Назначение |
|---|---|
| `manifest.json` | Описание расширения (MV3). |
| `background.js` | Открывает вкладку ЛК и внедряет панель. |
| `panel.js` | Интерфейс, выбор сертификата, подпись, запрос токена, QR. |
| `cz-qr-codec.js` | Сжатие JWT в `CZJ1` и обратная распаковка. |
| `cadesplugin_api.js` | Официальный мост КриптоПро (запасной вариант, если ЛК его не загрузил). |
| `qrcode.min.js` | Локальный генератор QR-кодов. |

Разбор исходного PDF-решения и найденных в нём ошибок:
[`docs/TOKEN_EXT_ANALYSIS.md`](../../docs/TOKEN_EXT_ANALYSIS.md).
