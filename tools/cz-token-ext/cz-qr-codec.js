"use strict";

/**
 * Компактное представление JWT для QR-кода.
 *
 * JWT состоит из трёх base64url-частей. Если положить его в QR как есть, QR
 * часто не вмещает токен (лимит QR версии 40/L — 2953 байта). Здесь:
 *   1. base64url-части декодируются в бинарные header/payload/signature;
 *   2. собирается контейнер:
 *        "CZJ1" | uint16 headerLen | header | uint32 payloadLen | payload | signature
 *   3. контейнер сжимается gzip;
 *   4. результат кодируется base64url и получает префикс "CZJ1:".
 *
 * Декодирование возвращает исходный JWT байт-в-байт (для стандартного JWT
 * без padding). Формат описан в README, раздел «Сжатый QR (CZJ1)».
 */
(function () {
  const PREFIX = "CZJ1:";
  const VERSION = 2;
  const MAGIC = [0x43, 0x5a, 0x4a, 0x31]; // "CZJ1"

  function bytesToBase64Url(bytes) {
    let binary = "";
    const chunk = 0x8000;
    for (let i = 0; i < bytes.length; i += chunk) {
      binary += String.fromCharCode.apply(null, bytes.subarray(i, i + chunk));
    }
    return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
  }

  function base64UrlToBytes(text) {
    let value = String(text).replace(/-/g, "+").replace(/_/g, "/");
    while (value.length % 4) value += "=";
    const binary = atob(value);
    const bytes = new Uint8Array(binary.length);
    for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
    return bytes;
  }

  function splitJwt(token) {
    const chunks = String(token).split(".");
    if (chunks.length !== 3 || !chunks[0] || !chunks[1] || !chunks[2]) {
      throw new Error("Токен не похож на JWT: ожидаются три части через точку.");
    }
    return {
      header: base64UrlToBytes(chunks[0]),
      payload: base64UrlToBytes(chunks[1]),
      signature: base64UrlToBytes(chunks[2])
    };
  }

  function makeContainer(parts) {
    const size = 4 + 2 + parts.header.length + 4 + parts.payload.length + parts.signature.length;
    const bytes = new Uint8Array(size);
    const view = new DataView(bytes.buffer);
    bytes.set(MAGIC, 0);
    view.setUint16(4, parts.header.length, false);
    bytes.set(parts.header, 6);
    let offset = 6 + parts.header.length;
    view.setUint32(offset, parts.payload.length, false);
    offset += 4;
    bytes.set(parts.payload, offset);
    offset += parts.payload.length;
    bytes.set(parts.signature, offset);
    return bytes;
  }

  async function gzip(bytes) {
    if (typeof CompressionStream !== "function") {
      throw new Error("Браузер не поддерживает сжатие (CompressionStream).");
    }
    const stream = new Blob([bytes]).stream().pipeThrough(new CompressionStream("gzip"));
    return new Uint8Array(await new Response(stream).arrayBuffer());
  }

  async function gunzip(bytes) {
    if (typeof DecompressionStream !== "function") {
      throw new Error("Браузер не поддерживает распаковку (DecompressionStream).");
    }
    const stream = new Blob([bytes]).stream().pipeThrough(new DecompressionStream("gzip"));
    return new Uint8Array(await new Response(stream).arrayBuffer());
  }

  async function encode(token) {
    return PREFIX + bytesToBase64Url(await gzip(makeContainer(splitJwt(token))));
  }

  async function decode(payload) {
    const text = String(payload || "");
    if (!text.startsWith(PREFIX)) return text;

    const raw = await gunzip(base64UrlToBytes(text.slice(PREFIX.length)));
    if (raw.length < 10) throw new Error("Слишком короткий контейнер CZJ1.");
    for (let i = 0; i < MAGIC.length; i++) {
      if (raw[i] !== MAGIC[i]) throw new Error("Неверная сигнатура контейнера CZJ1.");
    }

    const view = new DataView(raw.buffer, raw.byteOffset, raw.byteLength);
    let offset = 4;
    const headerLen = view.getUint16(offset, false);
    offset += 2;
    if (offset + headerLen + 4 > raw.length) throw new Error("Повреждён контейнер CZJ1 (header).");
    const header = raw.slice(offset, offset + headerLen);
    offset += headerLen;

    const payloadLen = view.getUint32(offset, false);
    offset += 4;
    if (offset + payloadLen > raw.length) throw new Error("Повреждён контейнер CZJ1 (payload).");
    const body = raw.slice(offset, offset + payloadLen);
    offset += payloadLen;
    const signature = raw.slice(offset);

    return [header, body, signature].map(bytesToBase64Url).join(".");
  }

  function framePrefix(mode, index, total) {
    return "CZJ2:" + mode + ":" + index + "/" + total + ":";
  }

  function splitFrames(mode, body, maxLength) {
    if (!body) return [];
    const limit = Number(maxLength) > 0 ? Number(maxLength) : 2900;
    let total = 1;
    for (;;) {
      const prefix = framePrefix(mode, total, total);
      const chunkSize = Math.ceil(body.length / total);
      if (chunkSize + prefix.length <= limit) {
        const frames = [];
        for (let i = 1; i <= total; i++) {
          frames.push(
            framePrefix(mode, i, total) +
            body.slice((i - 1) * chunkSize, i * chunkSize)
          );
        }
        return frames;
      }
      total++;
      if (total > 100) throw new Error("Слишком длинный токен для QR-кода.");
    }
  }

  function parseFrame(frame) {
    const match = /^CZJ2:([ZR]):(\d+)\/(\d+):(.*)$/.exec(String(frame));
    if (!match) return null;
    return {
      mode: match[1],
      index: Number(match[2]),
      total: Number(match[3]),
      chunk: match[4]
    };
  }

  async function assembleFrames(frames) {
    const list = Array.isArray(frames) ? frames : [frames];
    const parsed = list.map(parseFrame);
    if (parsed.some((item) => !item)) {
      if (list.length !== 1) throw new Error("Это не набор частей CZJ2.");
      return decode(list[0]);
    }

    const mode = parsed[0].mode;
    const total = parsed[0].total;
    if (parsed.some((item) => item.mode !== mode || item.total !== total)) {
      throw new Error("Части CZJ2 относятся к разным наборам.");
    }
    const chunks = new Map();
    for (const item of parsed) {
      if (item.index < 1 || item.index > total) throw new Error("Неверный номер части CZJ2.");
      chunks.set(item.index, item.chunk);
    }
    if (chunks.size !== total) throw new Error("Не хватает частей CZJ2.");
    const body = Array.from({ length: total }, (_, i) => chunks.get(i + 1)).join("");
    return mode === "Z" ? decode(PREFIX + body) : body;
  }

  window.CzQrCodec = {
    version: VERSION,
    prefix: PREFIX,
    encode,
    decode,
    splitFrames,
    parseFrame,
    assembleFrames
  };
})();
