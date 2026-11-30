"use strict";

/**
 * Фоновая логика расширения.
 *
 * По клику на иконку:
 *  1. находит/открывает вкладку markirovka.crpt.ru;
 *  2. дожидается загрузки (с таймаутом — SPA может не прислать status=complete);
 *  3. при необходимости подгружает официальный cadesplugin_api.js и qrcode.min.js
 *     в MAIN world страницы;
 *  4. внедряет panel.js.
 *
 * Панель живёт в MAIN world, потому что только там доступен window.cadesplugin,
 * который создаёт КриптоПро ЭЦП Browser Plug-in.
 */

const ORIGIN = "https://markirovka.crpt.ru";
const START_URL = ORIGIN + "/login-kep";
const TAB_URL_PATTERN = ORIGIN + "/*";
const LOAD_TIMEOUT_MS = 12000;
const INJECT_ATTEMPTS = 8;
const INJECT_RETRY_MS = 600;

chrome.action.onClicked.addListener((tab) => {
  run(tab).catch((err) => reportError(err));
});

async function run(clickedTab) {
  await setBadge("");

  let target = null;
  if (clickedTab && typeof clickedTab.url === "string" && clickedTab.url.startsWith(ORIGIN)) {
    target = clickedTab;
  }

  if (!target) {
    const existing = await chrome.tabs.query({ url: TAB_URL_PATTERN });
    if (existing.length > 0) {
      target = existing[0];
      await chrome.tabs.update(target.id, { active: true });
      if (typeof target.windowId === "number") {
        await chrome.windows.update(target.windowId, { focused: true }).catch(() => {});
      }
    } else {
      target = await chrome.tabs.create({ url: START_URL, active: true });
      await waitForComplete(target.id, LOAD_TIMEOUT_MS);
    }
  }

  await injectInto(target.id);
}

function waitForComplete(tabId, timeoutMs) {
  return new Promise((resolve) => {
    let settled = false;
    const finish = () => {
      if (settled) return;
      settled = true;
      chrome.tabs.onUpdated.removeListener(onUpdated);
      clearTimeout(timer);
      resolve();
    };
    const onUpdated = (id, info) => {
      if (id === tabId && info.status === "complete") finish();
    };
    const timer = setTimeout(finish, timeoutMs);
    chrome.tabs.onUpdated.addListener(onUpdated);
    chrome.tabs.get(tabId).then((t) => {
      if (t && t.status === "complete") finish();
    }).catch(() => {});
  });
}

async function injectInto(tabId) {
  let lastError = null;
  for (let attempt = 0; attempt < INJECT_ATTEMPTS; attempt++) {
    try {
      await injectDependencies(tabId);
      await chrome.scripting.executeScript({
        target: { tabId },
        world: "MAIN",
        files: ["panel.js"]
      });
      await setBadge("");
      return;
    } catch (err) {
      // Страница могла перейти на другой URL или ещё не создать document —
      // повторяем всю последовательность целиком.
      lastError = err;
      await delay(INJECT_RETRY_MS);
    }
  }
  throw lastError || new Error("Не удалось открыть панель на странице Честного ЗНАКа.");
}

async function injectDependencies(tabId) {
  // Отключаем навязчивые окна установки плагина, как это делает сам ЛК ЧЗ.
  await chrome.scripting.executeScript({
    target: { tabId },
    world: "MAIN",
    func: () => {
      window.cadesplugin_skip_extension_install = true;
      window.allow_firefox_cadesplugin_async = true;
    }
  });

  const hasCades = await evalInPage(tabId, () => typeof window.cadesplugin !== "undefined");
  if (!hasCades) {
    await chrome.scripting.executeScript({
      target: { tabId },
      world: "MAIN",
      files: ["cadesplugin_api.js"]
    });
  }

  const hasQr = await evalInPage(tabId, () => window.__czQrReady === true);
  if (!hasQr) {
    await chrome.scripting.executeScript({
      target: { tabId },
      world: "MAIN",
      files: ["qrcode.min.js"]
    });
    await evalInPage(tabId, () => {
      window.__czQrReady = true;
      return true;
    });
  }

  const hasCodec = await evalInPage(
    tabId,
    () => Boolean(window.CzQrCodec) && window.CzQrCodec.version >= 2
  );
  if (!hasCodec) {
    await chrome.scripting.executeScript({
      target: { tabId },
      world: "MAIN",
      files: ["cz-qr-codec.js"]
    });
  }
}

async function evalInPage(tabId, func) {
  const results = await chrome.scripting.executeScript({
    target: { tabId },
    world: "MAIN",
    func
  });
  return results && results[0] ? results[0].result : undefined;
}

async function setBadge(text) {
  try {
    await chrome.action.setBadgeText({ text });
    await chrome.action.setBadgeBackgroundColor({ color: "#dc2626" });
    await chrome.action.setTitle({
      title: text ? "Токен True API: ошибка. Подробности в консоли расширения." : "Получить токен True API"
    });
  } catch (_) {
    // Badge API может быть недоступен на некоторых сборках Chromium.
  }
}

function reportError(err) {
  const message = err && err.message ? err.message : String(err);
  console.error("[cz-token] " + message, err);
  setBadge("!").catch(() => {});
}

function delay(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}
