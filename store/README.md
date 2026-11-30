# Материалы для магазинов расширений

Здесь лежит только то, что нужно для карточки расширения «Токен True API для
ЧЗ» в Chrome Web Store и Opera Add-ons. Готовых архивов в репозитории нет:
`cz-token-ext-1.1.6.zip` и `cz-token-ext-store-1.1.6.zip` приложены к релизу
`ext-v1.1.6` на странице Releases.

## Скриншоты и промо

| Файл | Для чего |
|---|---|
| `web-extension/chrome-1280x800.png` | скриншот для Chrome Web Store (1280×800) |
| `web-extension/opera-800x600.png` | скриншот для Opera Add-ons (800×600) |
| `web-extension/promo-440x280.png` | small promo tile для Chrome (440×280) |
| `web-extension/opera-promo-300x188.png` | promotional image для Opera (300×188) |

Иконки расширения — `../tools/cz-token-ext/icons/`: 16, 32, 48, 64, 128, 256,
512. Для Media в Opera нужен `icon64.png`; `icon128.png` указан в
`manifest.json`.

## Тексты и инструкции

- `../docs/STORE_LISTING.md` — название, описание, категории, ссылки.
- `../docs/STORE_PUBLISHING_GUIDE.md` — пошаговая публикация в Chrome Web
  Store и Opera Add-ons.
- `../docs/PRIVACY_POLICY.md` — политика конфиденциальности.
- `../docs/USER_GUIDE_EXTENSION.md` — инструкция для пользователя.

Сборка архивов:

```powershell
./tools/pack-cz-token-ext.ps1
./tools/pack-cz-token-ext-store.ps1
```

Оба скрипта кладут результат в `dist/`; эта папка в `.gitignore`.
