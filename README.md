# RezkaCDNSwitcher — плагин (.dylib) выбора CDN для HDRezka (iOS)

**Скачать последнюю сборку прямо на iPhone:**
[RezkaCDNSwitcher.dylib (прямая ссылка)](https://github.com/nailiy/RezkaCDNSwitcher/releases/latest/download/RezkaCDNSwitcher.dylib) • [Все релизы](https://github.com/nailiy/RezkaCDNSwitcher/releases) • [Приложение HDRezka для iOS (Telegram)](https://t.me/apphdrios)

Лёгкий нативный `.dylib` (`arm64`, iOS 16+) для вшивания в [HDRezka.ipa](https://t.me/apphdrios):
- Перехватывает видеопотоки `HDRezka` (`NSURLSession`, `AVURLAsset`, `AVPlayerItem`, `CustomAVAssetResourceLoaderDelegate` HLS `.m3u8` и ссылки для **Infuse**) и на лету перенаправляет `voidviral.org` / `*.voidviral.org` на выбранный быстрый зарубежный узел.
- Добавляет синюю кнопку **`🌐 CDN`** в левый верхний угол вкладки **Профиль** внутри `HDRezka`.
- **Автообновление списка узлов:** GitHub Actions каждый час сканирует `*.voidviral.org` и обновляет `cdns.json` (добавляет новые живые узлы и убирает упавшие).
- **Умная проверка на iPhone:** при запуске и при открытии меню **`🌐 CDN`** плагин подтягивает свежий `cdns.json`, замеряет пинг с вашей текущей сети, скрывает недоступные узлы, сортирует живые от самого быстрого к медленному и **автоматически переключается на самый быстрый живой узел**, если текущий выбранный отвалился.
- Не требует отдельного приложения, VPN, джейлбрейка, специальных прав (`Entitlements`) или CA-сертификатов.

## Совместимость и способы установки

Плагин работает с **любым сертификатом** (официальный Apple Developer, покупной `.p12 + .mobileprovision`, бесплатный Apple ID на 7 дней или TrollStore) и любым инструментом инжекта `.dylib`:

- **На iPhone:** GBox, ESign, Feather, KSign, Scarlet, TrollFools (для TrollStore).
- **На Mac / Windows:** Sideloadly (*Advanced Options → Inject dylibs/frameworks*), либо инжект через Cyan / Azule + подпись официальным сертификатом в iOS App Signer / Xcode.

### Пример установки (на базе GBox)

1. Откройте на iPhone прямую ссылку [RezkaCDNSwitcher.dylib](https://github.com/nailiy/RezkaCDNSwitcher/releases/latest/download/RezkaCDNSwitcher.dylib) в Safari и нажмите **Загрузить**.
2. В **GBox** (или аналогично в ESign / Feather) выберите ваш `HDRezka.ipa` → нажмите **Подписать (Sign)**.
3. В разделе **Внедрить библиотеку (Inject Dylib / Add Library)** добавьте скачанный `RezkaCDNSwitcher.dylib`.
4. Подпишите вашим сертификатом и нажмите **Установить**.
5. Откройте `HDRezka` → вкладка **Профиль** → синяя кнопка **`🌐 CDN`** в левом верхнем углу.
