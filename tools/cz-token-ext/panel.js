"use strict";

/**
 * Панель получения временного токена True API.
 *
 * Выполняется в MAIN world страницы markirovka.crpt.ru: только оттуда доступен
 * window.cadesplugin (КриптоПро ЭЦП Browser Plug-in) и тот же origin, что у ЛК.
 *
 * Ничего не отправляется наружу, кроме двух штатных запросов True API:
 *   GET  /api/v3/true-api/auth/key
 *   POST /api/v3/true-api/auth/simpleSignIn
 */

(() => {
  const HOST_ID = "cz-token-panel-host";
  const TOKENS_KEY = "cz_true_api_tokens_v3";
  const LEGACY_TOKEN_KEY = "cz_true_api_token_v2";
  const THUMB_KEY = "cz_last_thumbprint_v2";
  const SETTINGS_KEY = "cz_token_settings_v1";
  const API = "https://markirovka.crpt.ru/api/v3/true-api";
  const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
  const MAX_QR_BYTES = 2900; // предел QR версии 40 при коррекции L — 2953 байта
  const QR_PART_MS = 2500;   // сколько показывать одну часть составного QR

  const previousHost = document.getElementById(HOST_ID);
  if (previousHost) previousHost.remove();

  // ---------------------------------------------------------------------------
  // Утилиты
  // ---------------------------------------------------------------------------

  function h(tag, props, ...children) {
    const node = document.createElement(tag);
    if (props) {
      for (const [key, value] of Object.entries(props)) {
        if (value === undefined || value === null || value === false) continue;
        if (key === "class") node.className = value;
        else if (key === "text") node.textContent = value;
        else if (key === "on") {
          for (const [event, handler] of Object.entries(value)) {
            node.addEventListener(event, handler);
          }
        } else if (key === "checked" || key === "disabled" || key === "readOnly") {
          node[key] = Boolean(value);
        } else {
          node.setAttribute(key, String(value));
        }
      }
    }
    for (const child of children) {
      if (child === undefined || child === null || child === false) continue;
      node.append(child);
    }
    return node;
  }

  function readJson(key) {
    try {
      const raw = localStorage.getItem(key);
      return raw ? JSON.parse(raw) : null;
    } catch (_) {
      return null;
    }
  }

  function writeJson(key, value) {
    try {
      localStorage.setItem(key, JSON.stringify(value));
    } catch (_) {
      // localStorage может быть недоступен в приватном режиме — не критично.
    }
  }

  function readRaw(key) {
    try {
      return localStorage.getItem(key);
    } catch (_) {
      return null;
    }
  }

  function writeRaw(key, value) {
    try {
      localStorage.setItem(key, value);
    } catch (_) {}
  }

  function base64Utf8(text) {
    const bytes = new TextEncoder().encode(text);
    let binary = "";
    const chunk = 0x8000;
    for (let i = 0; i < bytes.length; i += chunk) {
      binary += String.fromCharCode.apply(null, bytes.subarray(i, i + chunk));
    }
    return btoa(binary);
  }

  function utf8Length(text) {
    try {
      return new TextEncoder().encode(String(text)).length;
    } catch (_) {
      return String(text).length;
    }
  }

  function makeFrames(mode, body) {
    if (window.CzQrCodec && typeof window.CzQrCodec.splitFrames === "function") {
      return window.CzQrCodec.splitFrames(mode, body, MAX_QR_BYTES);
    }
    return [];
  }

  async function buildQrPayload(token) {
    const bytes = utf8Length(token);
    if (UUID_RE.test(token)) {
      return { frames: [token], compressed: false, rawBytes: bytes };
    }

    // JWT сжимаем всегда; если один QR не вмещает — режем на части.
    let encoded = null;
    if (window.CzQrCodec && typeof window.CzQrCodec.encode === "function") {
      try {
        encoded = await window.CzQrCodec.encode(token);
      } catch (_) {
        // Не JWT или нет CompressionStream.
      }
    }

    if (encoded && encoded.length <= MAX_QR_BYTES) {
      return { frames: [encoded], compressed: true, rawBytes: bytes };
    }
    if (encoded) {
      return {
        frames: makeFrames("Z", encoded.slice("CZJ1:".length)),
        compressed: true,
        rawBytes: bytes
      };
    }
    if (bytes <= MAX_QR_BYTES) {
      return { frames: [token], compressed: false, rawBytes: bytes };
    }
    return { frames: makeFrames("R", token), compressed: false, rawBytes: bytes };
  }

  function jwtExpiry(token) {
    const parts = String(token || "").split(".");
    if (parts.length !== 3) return 0;
    try {
      let payload = parts[1].replace(/-/g, "+").replace(/_/g, "/");
      while (payload.length % 4) payload += "=";
      const parsed = JSON.parse(atob(payload));
      return parsed && typeof parsed.exp === "number" ? parsed.exp * 1000 : 0;
    } catch (_) {
      return 0;
    }
  }

  function resolveExpiry(response, token) {
    const payload = response && response.data && typeof response.data === "object" ? response.data : null;
    const candidates = [
      response && response.expireDate,
      response && response.expiresAt,
      payload && payload.expireDate,
      payload && payload.expiresAt
    ];
    for (const value of candidates) {
      if (!value) continue;
      if (typeof value === "number") {
        // Абсолютное время: миллисекунды или секунды Unix. Числа меньше 1e9 —
        // это, скорее, длительность, а не дата; такие не используем.
        if (value > 1e12) return value;
        if (value > 1e9) return value * 1000;
        continue;
      }
      const parsed = Date.parse(value);
      if (Number.isFinite(parsed)) return parsed;
    }
    const fromJwt = jwtExpiry(token);
    if (fromJwt) return fromJwt;
    // Документация True API: срок действия токена 10 или 12 часов.
    // Если сервер не сообщил срок, берём осторожные 10 часов.
    return Date.now() + 10 * 60 * 60 * 1000;
  }

  // simpleSignIn с unitedToken: true возвращает UUID в поле uuidToken,
  // обычный JWT — в token. На всякий случай поддерживаем обёртку data и
  // поле access_token (united-auth).
  function extractToken(response) {
    const data = response && typeof response.data === "object" ? response.data : null;
    const candidates = [
      response && response.uuidToken,
      data && data.uuidToken,
      response && response.token,
      response && response.access_token,
      data && data.token,
      data && data.access_token,
      typeof (response && response.data) === "string" ? response.data : null
    ];
    for (const value of candidates) {
      if (typeof value === "string" && value.trim()) return value.trim();
    }
    return "";
  }

  function normalizeThumbprint(thumbprint) {
    return String(thumbprint || "").replace(/\s+/g, "").toUpperCase();
  }

  function readTokenMap() {
    const map = readJson(TOKENS_KEY);
    return map && typeof map === "object" && !Array.isArray(map) ? map : {};
  }

  function loadTokenFor(thumbprint) {
    const key = normalizeThumbprint(thumbprint);
    if (!key) return null;

    const map = readTokenMap();
    const entry = map[key];
    if (!entry || typeof entry.token !== "string" || !entry.token) return null;

    if (!Number.isFinite(entry.expiresAt) || entry.expiresAt <= Date.now() + 60_000) {
      delete map[key];
      writeJson(TOKENS_KEY, map);
      return null;
    }
    return entry;
  }

  function saveTokenFor(thumbprint, token, expiresAt) {
    const key = normalizeThumbprint(thumbprint);
    if (!key) return;

    const map = readTokenMap();
    map[key] = { token, expiresAt, savedAt: Date.now() };
    writeJson(TOKENS_KEY, map);
  }

  function migrateLegacyToken() {
    const legacy = readJson(LEGACY_TOKEN_KEY);
    if (!legacy || typeof legacy.token !== "string" || !legacy.token) return;

    const key = normalizeThumbprint(legacy.thumbprint);
    if (key && Number.isFinite(legacy.expiresAt) && legacy.expiresAt > Date.now() + 60_000) {
      const map = readTokenMap();
      if (!map[key]) {
        map[key] = { token: legacy.token, expiresAt: legacy.expiresAt, savedAt: legacy.savedAt || Date.now() };
        writeJson(TOKENS_KEY, map);
      }
    }
    try {
      localStorage.removeItem(LEGACY_TOKEN_KEY);
    } catch (_) {}
  }

  const CP_ERRORS = [
    ["0x8009000D", "Нет доступа к закрытому ключу: неверный ПИН или ввод пароля отменён."],
    ["0x8010006E", "Действие отменено пользователем."],
    ["0x800B0101", "Истёк или ещё не наступил срок действия сертификата."],
    ["0x8009200B", "Не найден закрытый ключ. Проверьте, что сертификат установлен вместе с ключом."],
    ["0x80092004", "Объект или свойство не найдено."]
  ];

  function formatError(err) {
    let text = "";
    try {
      if (window.cadesplugin && typeof window.cadesplugin.getLastError === "function") {
        text = String(window.cadesplugin.getLastError(err) || "");
      }
    } catch (_) {}
    if (!text) text = String((err && err.message) || err || "Неизвестная ошибка");
    for (const [code, hint] of CP_ERRORS) {
      if (text.includes(code)) return hint + " (" + code + ")";
    }
    return text;
  }

  async function copyText(text) {
    try {
      await navigator.clipboard.writeText(text);
      return true;
    } catch (_) {
      try {
        const area = document.createElement("textarea");
        area.value = text;
        area.setAttribute("readonly", "");
        area.style.position = "fixed";
        area.style.left = "-9999px";
        document.body.appendChild(area);
        area.select();
        const ok = document.execCommand("copy");
        area.remove();
        return ok;
      } catch (_) {
        return false;
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Криптография
  // ---------------------------------------------------------------------------

  async function getPlugin() {
    const raw = window.cadesplugin;
    if (!raw) {
      throw new Error(
        "КриптоПро ЭЦП Browser Plug-in не обнаружен. Установите плагин и перезапустите браузер."
      );
    }

    // В cadesplugin_api.js window.cadesplugin — это Promise, который
    // резолвится в undefined, а методы (CreateObjectAsync и константы)
    // висят на самом Promise. Ждём загрузку плагина.
    await raw;

    if (typeof raw.CreateObjectAsync !== "function") {
      throw new Error(
        "Версия плагина КриптоПро устарела. Обновите КриптоПро ЭЦП Browser Plug-in."
      );
    }

    // Нельзя вернуть raw из async-функции: await развернёт Promise в undefined.
    // Копируем API в обычный объект.
    const api = {};
    for (const key of Object.keys(raw)) {
      if (key === "then" || key === "catch" || key === "finally") continue;
      const value = raw[key];
      api[key] = typeof value === "function" ? value.bind(raw) : value;
    }
    return api;
  }

  async function openMyStore(plugin) {
    const store = await plugin.CreateObjectAsync("CAdESCOM.Store");
    await store.Open(
      plugin.CAPICOM_CURRENT_USER_STORE,
      plugin.CAPICOM_MY_STORE,
      plugin.CAPICOM_STORE_OPEN_MAXIMUM_ALLOWED
    );
    return store;
  }

  function splitDistinguishedName(subject) {
    const parts = [];
    let current = "";
    let inQuotes = false;

    for (let i = 0; i < subject.length; i++) {
      const ch = subject[i];
      if (ch === "\\" && i + 1 < subject.length) {
        current += ch + subject[++i];
        continue;
      }
      if (ch === '"') {
        inQuotes = !inQuotes;
        current += ch;
        continue;
      }
      if (ch === "," && !inQuotes) {
        parts.push(current);
        current = "";
        continue;
      }
      current += ch;
    }
    if (current) parts.push(current);
    return parts;
  }

  function getRdnValue(subject, name) {
    const wanted = String(name).toUpperCase();
    for (const part of splitDistinguishedName(String(subject || ""))) {
      const index = part.indexOf("=");
      if (index < 1) continue;
      if (part.slice(0, index).trim().toUpperCase() !== wanted) continue;

      let value = part.slice(index + 1).trim();
      if (value.length >= 2 && value.startsWith('"') && value.endsWith('"')) {
        value = value.slice(1, -1).replace(/""/g, '"');
      }
      return value.replace(/\\,/g, ",");
    }
    return "";
  }

  function certificateLabel(subject, validTo) {
    const cn = getRdnValue(subject, "CN");
    const o = getRdnValue(subject, "O");
    const ou = getRdnValue(subject, "OU");
    let inn = getRdnValue(subject, "ИНН");
    if (!inn) inn = getRdnValue(subject, "INN");

    const legalForm = /^\s*(ООО|ОАО|ЗАО|ПАО|АО|ИП|ФГУП|ГУП|МУП)(\s|$|")/i;
    let name = cn || o || "Сертификат";

    if (o) {
      if (!cn) name = o;
      else if (/^\s*(ООО|ОАО|ЗАО|ПАО|АО|ИП)\s*$/i.test(cn)) name = o;
      else if (o.toUpperCase().startsWith(cn.toUpperCase())) name = o;
      else if (!legalForm.test(cn) && legalForm.test(o)) name = cn + " (" + o + ")";
    }
    if (/^\s*(ООО|ОАО|ЗАО|ПАО|АО|ИП)\s*$/i.test(name) && ou) name = ou;
    if (name.length > 70) name = name.slice(0, 67) + "…";

    const parts = [name];
    if (inn) parts.push("ИНН " + inn);
    parts.push("до " + validTo.toLocaleDateString("ru-RU"));
    return parts.join(", ");
  }

  async function listCertificates() {
    const plugin = await getPlugin();
    const store = await openMyStore(plugin);
    try {
      const certificates = await store.Certificates;
      const count = await certificates.Count;
      const now = Date.now();
      const result = [];

      for (let i = 1; i <= count; i++) {
        try {
          const cert = await certificates.Item(i);
          const validTo = new Date(await cert.ValidToDate);
          if (!Number.isFinite(validTo.getTime()) || validTo.getTime() <= now) continue;

          let hasKey = true;
          if (typeof cert.HasPrivateKey === "function") {
            hasKey = await cert.HasPrivateKey();
          }
          if (!hasKey) continue;

          const subject = String(await cert.SubjectName);
          const thumbprint = String(await cert.Thumbprint).replace(/\s+/g, "");
          result.push({
            thumbprint,
            label: certificateLabel(subject, validTo)
          });
        } catch (_) {
          // Один битый сертификат не должен ломать весь список.
        }
      }
      return result;
    } finally {
      try {
        await store.Close();
      } catch (_) {}
    }
  }

  async function signChallenge(thumbprint, challenge) {
    const plugin = await getPlugin();
    const store = await openMyStore(plugin);
    try {
      const certificates = await store.Certificates;
      const found = await certificates.Find(
        plugin.CAPICOM_CERTIFICATE_FIND_SHA1_HASH,
        thumbprint
      );
      if ((await found.Count) === 0) {
        throw new Error("Выбранный сертификат не найден в хранилище «Личное».");
      }
      const cert = await found.Item(1);

      const signer = await plugin.CreateObjectAsync("CAdESCOM.CPSigner");
      await signer.propset_Certificate(cert);
      await signer.propset_CheckCertificate(true);
      await signer.propset_Options(plugin.CAPICOM_CERTIFICATE_INCLUDE_WHOLE_CHAIN);

      const signedData = await plugin.CreateObjectAsync("CAdESCOM.CadesSignedData");
      await signedData.propset_ContentEncoding(plugin.CADESCOM_BASE64_TO_BINARY);
      // True API ждёт подпись строки data (она приходит hex-строкой).
      // Передаём её в base64, плагин декодирует и подписывает исходные байты.
      await signedData.propset_Content(base64Utf8(challenge));

      // false = присоединённая подпись (CAdES-BES), как требует simpleSignIn.
      const signature = await signedData.SignCades(
        signer,
        plugin.CADESCOM_CADES_BES,
        false
      );
      return String(signature).replace(/[\r\n]/g, "");
    } finally {
      try {
        await store.Close();
      } catch (_) {}
    }
  }

  // ---------------------------------------------------------------------------
  // HTTP
  // ---------------------------------------------------------------------------

  async function apiRequest(path, options) {
    const response = await fetch(API + path, {
      cache: "no-store",
      credentials: "same-origin",
      ...options
    });
    const raw = await response.text();
    let data = null;
    try {
      data = raw ? JSON.parse(raw) : null;
    } catch (_) {}

    if (!response.ok) {
      const message =
        (data && (data.error_message || data.message || data.description)) ||
        "HTTP " + response.status + (raw && raw.length < 300 ? ": " + raw : "");
      const error = new Error(String(message));
      error.status = response.status;
      error.payload = data;
      throw error;
    }
    if (!data) throw new Error("Сервер вернул пустой ответ.");
    return data;
  }

  // ---------------------------------------------------------------------------
  // Интерфейс
  // ---------------------------------------------------------------------------

  const host = document.createElement("div");
  host.id = HOST_ID;
  const shadow = host.attachShadow({ mode: "open" });

  const css = `
    :host {
      all: initial;
      position: fixed;
      top: 16px;
      right: 16px;
      z-index: 2147483647;
      display: block;
    }
    * { box-sizing: border-box; }
    .panel {
      width: 372px;
      max-height: calc(100vh - 32px);
      overflow: auto;
      padding: 16px;
      border: 1px solid #d1d5db;
      border-radius: 12px;
      background: #ffffff;
      color: #1f2937;
      box-shadow: 0 12px 32px rgba(0, 0, 0, 0.28);
      font-family: system-ui, -apple-system, "Segoe UI", Roboto, sans-serif;
      font-size: 14px;
      line-height: 1.4;
    }
    .head {
      display: flex;
      align-items: flex-start;
      justify-content: space-between;
      gap: 8px;
      margin-bottom: 12px;
    }
    .title { font-size: 15px; font-weight: 700; }
    .subtitle { margin-top: 2px; font-size: 12px; font-weight: 400; color: #6b7280; }
    .close {
      flex: 0 0 auto;
      width: 28px;
      height: 28px;
      border: 0;
      border-radius: 6px;
      background: transparent;
      color: #6b7280;
      font-size: 20px;
      line-height: 1;
      cursor: pointer;
    }
    .close:hover { background: #f3f4f6; color: #111827; }
    .row { display: flex; gap: 6px; margin-bottom: 10px; }
    .grow { flex: 1 1 auto; min-width: 0; }
    label.field { display: block; margin-bottom: 4px; font-size: 12px; color: #4b5563; }
    select, input[type="text"] {
      width: 100%;
      padding: 8px;
      border: 1px solid #cbd5e1;
      border-radius: 8px;
      background: #fff;
      color: #111827;
      font: inherit;
      font-size: 13px;
    }
    input[type="text"]:focus, select:focus { outline: 2px solid #93c5fd; outline-offset: 0; }
    select:disabled, input:disabled { background: #f9fafb; color: #6b7280; }
    button {
      border: 1px solid #cbd5e1;
      border-radius: 8px;
      background: #f3f4f6;
      color: #111827;
      font: inherit;
      cursor: pointer;
    }
    button:hover:not(:disabled) { background: #e5e7eb; }
    button:disabled { cursor: default; opacity: 0.6; }
    .icon-btn { width: 38px; flex: 0 0 38px; font-size: 16px; }
    .primary {
      width: 100%;
      padding: 10px;
      border: 0;
      background: #16a34a;
      color: #fff;
      font-weight: 600;
    }
    .primary:hover:not(:disabled) { background: #15803d; }
    .primary:disabled { background: #9ca3af; }
    details { margin: 0 0 10px; }
    summary { cursor: pointer; font-size: 12px; color: #4b5563; user-select: none; }
    details .body { padding-top: 8px; }
    .check { display: flex; align-items: flex-start; gap: 6px; margin: 6px 0; font-size: 12px; color: #374151; }
    .check input { margin-top: 2px; }
    .hint { margin-top: 4px; font-size: 11px; color: #6b7280; }
    .status { margin-top: 10px; font-size: 13px; color: #374151; white-space: pre-line; word-break: break-word; }
    .status[data-kind="err"] { color: #dc2626; }
    .status[data-kind="ok"] { color: #15803d; }
    .status[data-kind="busy"] { color: #1d4ed8; }
    .result { display: none; margin-top: 12px; }
    .result.visible { display: block; }
    .qr {
      position: relative;
      display: flex;
      flex-direction: column;
      align-items: center;
      justify-content: center;
      padding: 10px;
      border: 1px solid #e5e7eb;
      border-radius: 8px;
      background: #fff;
    }
    .qr-progress { margin-bottom: 6px; text-align: center; font-size: 12px; color: #4b5563; }
    .qr-progress:empty { display: none; }
    .qr canvas { display: block !important; max-width: 100%; height: auto !important; }
    .qr img { display: none !important; }
    .qr-note { flex: 1 1 auto; padding: 4px; font-size: 12px; color: #4b5563; text-align: left; align-self: stretch; }
    .qr-note .hint { margin-top: 6px; }
    .qr.clickable { cursor: zoom-in; }
    .qr-overlay {
      position: fixed;
      inset: 0;
      z-index: 2147483647;
      display: flex;
      align-items: center;
      justify-content: center;
      background: #ffffff;
    }
    .qr-overlay-code { padding: 16px; background: #ffffff; }
    .qr-overlay-progress {
      position: absolute;
      top: 24px;
      left: 50%;
      transform: translateX(-50%);
      font-size: 14px;
      color: #374151;
    }
    .qr-overlay-progress:empty { display: none; }
    .qr-overlay-code canvas { display: block !important; width: min(88vmin, 760px) !important; height: auto !important; }
    .qr-overlay-code img { display: none !important; }
    .qr-overlay-close {
      position: absolute;
      top: 16px;
      right: 16px;
      width: 40px;
      height: 40px;
      border: 0;
      border-radius: 8px;
      background: #f3f4f6;
      color: #111827;
      font-size: 28px;
      line-height: 1;
      cursor: pointer;
    }
    .qr-overlay-close:hover { background: #e5e7eb; }
    .secondary { margin-top: 10px; padding: 7px 10px; font-size: 12px; }
    .fallback { margin-top: 8px; font-size: 12px; color: #6b7280; }
    .fallback:empty { display: none; }
    .fallback button { margin-top: 6px; }
  `;

  const sheet = new CSSStyleSheet();
  sheet.replaceSync(css);
  shadow.adoptedStyleSheets = [sheet];

  const certSelect = h("select", { class: "grow", disabled: true });
  const refreshBtn = h("button", { class: "icon-btn", type: "button", title: "Обновить список сертификатов" }, "↻");
  const getBtn = h("button", { class: "primary", type: "button", disabled: true }, "Получить токен");
  const statusEl = h("div", { class: "status" });
  const fallbackEl = h("div", { class: "fallback" });

  const qrEl = h("div", { class: "qr" });
  const qrProgressEl = h("div", { class: "qr-progress" });
  const resultEl = h("div", { class: "result" }, qrProgressEl, qrEl);

  const innInput = h("input", { type: "text", inputmode: "numeric", placeholder: "например, 7701234567" });
  const details = h("details", {},
    h("summary", {}, "Дополнительно"),
    h("div", { class: "body" },
      h("label", { class: "field" }, "ИНН организации (только для подписи по МЧД)"),
      innInput,
      h("div", { class: "hint" }, "Оставьте пустым, если подписываете ЭЦП руководителя/ИП.")
    )
  );

  const panel = h("div", { class: "panel" },
    h("div", { class: "head" },
      h("div", {},
        h("div", { class: "title" }, "Токен True API"),
        h("div", { class: "subtitle" }, "Честный ЗНАК · действует около 10 часов")
      ),
      h("button", { class: "close", type: "button", title: "Закрыть" }, "×")
    ),
    h("label", { class: "field" }, "Сертификат ЭЦП"),
    h("div", { class: "row" }, certSelect, refreshBtn),
    details,
    getBtn,
    statusEl,
    fallbackEl,
    resultEl
  );

  shadow.append(panel);
  (document.body || document.documentElement).appendChild(host);

  let qrSeq = 0;
  let qrFrames = [];
  let qrSmallTimer = 0;

  function stopSmallQrCycle() {
    if (qrSmallTimer) {
      clearInterval(qrSmallTimer);
      qrSmallTimer = 0;
    }
  }

  function drawQrFrame(container, text, size) {
    container.replaceChildren();
    if (typeof window.QRCode !== "function") {
      throw new Error("генератор QR не загрузился");
    }
    new window.QRCode(container, {
      text,
      width: size,
      height: size,
      colorDark: "#000000",
      colorLight: "#ffffff",
      correctLevel: window.QRCode.CorrectLevel.L
    });
  }

  function setStatus(text, kind) {
    statusEl.textContent = text;
    if (kind) statusEl.dataset.kind = kind;
    else delete statusEl.dataset.kind;
  }

  function setBusy(busy) {
    getBtn.disabled = busy || !certSelect.value;
    refreshBtn.disabled = busy;
    certSelect.disabled = busy;
    if (busy) getBtn.textContent = "Подождите…";
    else getBtn.textContent = resultEl.classList.contains("visible")
      ? "Получить новый токен"
      : "Получить токен";
  }

  function hideResult() {
    qrSeq++;
    stopSmallQrCycle();
    qrFrames = [];
    qrEl.classList.remove("clickable");
    qrProgressEl.textContent = "";
    resultEl.classList.remove("visible");
    qrEl.replaceChildren();
    fallbackEl.replaceChildren();
    getBtn.textContent = "Получить токен";
  }

  function showToken(token) {
    resultEl.classList.add("visible");
    fallbackEl.replaceChildren();
    qrProgressEl.textContent = "";
    getBtn.textContent = "Получить новый токен";
    renderQr(token);
  }

  function showQrFailure(token, message) {
    stopSmallQrCycle();
    qrFrames = [];
    resultEl.classList.remove("visible");
    qrEl.replaceChildren();
    qrProgressEl.textContent = "";
    qrEl.classList.remove("clickable");
    getBtn.textContent = "Получить токен";
    fallbackEl.replaceChildren(
      h("div", {}, message),
      h("button", {
        class: "secondary",
        type: "button",
        on: {
          click: async () => {
            const ok = await copyText(token);
            setStatus(
              ok ? "Токен скопирован в буфер обмена." : "Не удалось скопировать токен.",
              ok ? "ok" : "err"
            );
          }
        }
      }, "Скопировать токен")
    );
  }

  async function renderQr(token) {
    const seq = ++qrSeq;
    stopSmallQrCycle();
    qrFrames = [];
    qrEl.classList.remove("clickable");
    qrProgressEl.textContent = "";
    qrEl.replaceChildren(h("div", { class: "qr-note" }, "Готовлю QR…"));

    let payload;
    try {
      payload = await buildQrPayload(token);
    } catch (err) {
      payload = { frames: [], compressed: false, rawBytes: utf8Length(token), error: err };
    }
    if (seq !== qrSeq || !host.isConnected) return;

    const frames = payload && payload.frames;
    qrEl.replaceChildren();
    if (!frames || !frames.length) {
      const reason = payload.error ? " Сжатие не удалось: " + formatError(payload.error) + "." : "";
      showQrFailure(token, "QR не построен." + reason);
      return;
    }

    qrFrames = frames;
    try {
      if (frames.length === 1) {
        drawQrFrame(qrEl, frames[0], 300);
        qrProgressEl.textContent = "";
      } else {
        startSmallQrCycle(frames, token);
      }
      if (qrFrames.length) {
        qrEl.classList.add("clickable");
        qrEl.title = "Нажмите, чтобы увеличить";
      }
    } catch (err) {
      showQrFailure(token, "QR-код не построен: " + formatError(err) + ".");
    }
  }

  function startSmallQrCycle(frames, token) {
    stopSmallQrCycle();
    let index = 0;
    const draw = () => {
      if (!host.isConnected) {
        stopSmallQrCycle();
        return;
      }
      try {
        drawQrFrame(qrEl, frames[index], 300);
        qrProgressEl.textContent = "Часть " + (index + 1) + " из " + frames.length;
        index = (index + 1) % frames.length;
      } catch (err) {
        stopSmallQrCycle();
        showQrFailure(token, "QR-код не построен: " + formatError(err) + ".");
      }
    };
    draw();
    if (!qrFrames.length) return;
    qrSmallTimer = window.setInterval(draw, QR_PART_MS);
  }

  function openLargeQr(frames) {
    if (!frames || !frames.length) return;

    const overlay = h("div", { class: "qr-overlay" });
    const code = h("div", { class: "qr-overlay-code" });
    const progress = h("div", { class: "qr-overlay-progress" });
    const closeBtn = h("button", { class: "qr-overlay-close", type: "button", title: "Закрыть" }, "×");
    let timer = 0;
    let index = 0;

    const onKey = (event) => {
      if (event.key === "Escape") close();
    };
    const close = () => {
      if (timer) clearInterval(timer);
      overlay.remove();
      document.removeEventListener("keydown", onKey);
    };

    const draw = () => {
      if (!overlay.isConnected) {
        close();
        return;
      }
      try {
        drawQrFrame(code, frames[index], 760);
        if (frames.length > 1) {
          progress.textContent = "Часть " + (index + 1) + " из " + frames.length;
        }
        index = (index + 1) % frames.length;
      } catch (err) {
        if (timer) clearInterval(timer);
        code.replaceChildren(
          h("div", { class: "qr-note" }, "Не удалось построить крупный QR: " + formatError(err))
        );
      }
    };

    closeBtn.addEventListener("click", close);
    overlay.addEventListener("click", (event) => {
      if (event.target === overlay) close();
    });
    document.addEventListener("keydown", onKey);

    overlay.append(closeBtn, progress, code);
    shadow.append(overlay);
    draw();
    if (frames.length > 1) timer = window.setInterval(draw, QR_PART_MS);
  }

  function saveSettings() {
    writeJson(SETTINGS_KEY, {
      inn: innInput.value.replace(/[^\d]/g, "")
    });
  }

  // ---------------------------------------------------------------------------
  // Сценарии
  // ---------------------------------------------------------------------------

  function showCachedForSelected() {
    const thumbprint = certSelect.value;
    if (!thumbprint) {
      hideResult();
      return;
    }

    const cached = loadTokenFor(thumbprint);
    if (cached) {
      showToken(cached.token);
      setStatus("");
    } else {
      hideResult();
      setStatus("Для выбранного сертификата нет действующего токена. Нажмите «Получить токен».", "ok");
    }
  }

  async function loadCertificates() {
    certSelect.replaceChildren(new Option("Загрузка сертификатов…", ""));
    certSelect.disabled = true;
    refreshBtn.disabled = true;
    getBtn.disabled = true;
    setStatus("Читаю сертификаты из хранилища «Личное»…", "busy");

    try {
      const certificates = await listCertificates();
      certSelect.replaceChildren();
      if (certificates.length === 0) {
        certSelect.append(new Option("Действующие сертификаты с ключом не найдены", ""));
        setStatus(
          "Сертификат с закрытым ключом не найден. Подключите носитель ЭЦП, " +
          "проверьте хранилище «Личное» и нажмите ↻.",
          "err"
        );
        return;
      }

      const lastThumb = readRaw(THUMB_KEY);
      for (const item of certificates) {
        certSelect.append(
          new Option(item.label, item.thumbprint, false, item.thumbprint === lastThumb)
        );
      }
      if (!certSelect.value) certSelect.selectedIndex = 0;
      certSelect.disabled = false;
      refreshBtn.disabled = false;
      getBtn.disabled = false;

      showCachedForSelected();
    } catch (err) {
      certSelect.replaceChildren(new Option("Ошибка плагина ЭЦП", ""));
      setStatus("Плагин КриптоПро не отвечает: " + formatError(err), "err");
    }
  }

  async function requestToken() {
    const thumbprint = certSelect.value;
    if (!thumbprint) return;

    writeRaw(THUMB_KEY, thumbprint);
    saveSettings();
    setBusy(true);
    hideResult();

    try {
      setStatus("Шаг 1 из 3: запрашиваю строку авторизации…", "busy");
      const auth = await apiRequest("/auth/key");
      if (!auth.uuid || !auth.data) {
        throw new Error("Честный ЗНАК не вернул uuid/data для подписи.");
      }

      setStatus(
        "Шаг 2 из 3: подпишите строку в окне КриптоПро (введите ПИН, если он есть)…",
        "busy"
      );
      const signature = await signChallenge(thumbprint, auth.data);

      setStatus("Шаг 3 из 3: обмениваю подпись на токен…", "busy");
      const body = { uuid: auth.uuid, data: signature, unitedToken: true };
      const inn = innInput.value.replace(/[^\d]/g, "");
      if (inn) body.inn = inn;

      const response = await apiRequest("/auth/simpleSignIn", {
        method: "POST",
        headers: {
          "Content-Type": "application/json;charset=UTF-8",
          "Accept": "application/json"
        },
        body: JSON.stringify(body)
      });

      const token = extractToken(response);
      if (!token) {
        const keys = response && typeof response === "object" ? Object.keys(response).join(", ") : "";
        throw new Error(
          "Ответ simpleSignIn не содержит токена." + (keys ? " Поля ответа: " + keys : "")
        );
      }

      const expiresAt = resolveExpiry(response, token);
      saveTokenFor(thumbprint, token, expiresAt);
      showToken(token);
      setStatus("");
    } catch (err) {
      const suffix = err && err.status ? " (HTTP " + err.status + ")" : "";
      setStatus("Ошибка: " + formatError(err) + suffix, "err");
    } finally {
      setBusy(false);
    }
  }

  // ---------------------------------------------------------------------------
  // События и старт
  // ---------------------------------------------------------------------------

  panel.querySelector(".close").addEventListener("click", () => {
    stopSmallQrCycle();
    host.remove();
  });

  refreshBtn.addEventListener("click", () => loadCertificates());
  getBtn.addEventListener("click", () => requestToken());
  qrEl.addEventListener("click", () => {
    if (qrFrames.length) openLargeQr(qrFrames);
  });

  certSelect.addEventListener("change", () => {
    if (certSelect.value) writeRaw(THUMB_KEY, certSelect.value);
    getBtn.disabled = !certSelect.value;
    if (!certSelect.value) {
      hideResult();
      return;
    }
    showCachedForSelected();
  });

  innInput.addEventListener("change", saveSettings);

  host.addEventListener("keydown", (event) => {
    if (event.key === "Escape" && !shadow.querySelector(".qr-overlay")) {
      stopSmallQrCycle();
      host.remove();
    }
  });

  const settings = readJson(SETTINGS_KEY) || {};
  innInput.value = settings.inn || "";

  migrateLegacyToken();
  loadCertificates();
})();
