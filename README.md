# RezkaCDNSwitcher — плагин (.dylib) выбора CDN для HDRezka (iOS)

**Скачать последнюю сборку прямо на iPhone:**
[RezkaCDNSwitcher.dylib (прямая ссылка)](https://github.com/nailiy/RezkaCDNSwitcher/releases/latest/download/RezkaCDNSwitcher.dylib) • [Все релизы](https://github.com/nailiy/RezkaCDNSwitcher/releases)

Лёгкий нативный `.dylib` для вшивания в `HDRezka.ipa` через **GBox**:
- Перехватывает видеопотоки `HDRezka` (`NSURLSession`, `AVURLAsset`, `AVPlayerItem`, `CustomAVAssetResourceLoaderDelegate` HLS `.m3u8` и ссылки для **Infuse**) и на лету перенаправляет `voidviral.org` / `*.voidviral.org` на выбранный быстрый зарубежный узел.
- Добавляет синюю кнопку **`🌐 CDN`** в левый верхний угол вкладки **Профиль** внутри `HDRezka`.
- **Автообновление списка узлов:** GitHub Actions каждый час сканирует `*.voidviral.org` и обновляет `cdns.json` (добавляет новые живые узлы и убирает упавшие).
- **Умная проверка на iPhone:** при запуске и при открытии меню **`🌐 CDN`** плагин подтягивает свежий `cdns.json`, замеряет пинг с вашей текущей сети, скрывает недоступные узлы, сортирует живые от самого быстрого к медленному и **автоматически переключается на самый быстрый живой узел**, если текущий выбранный отвалился.
- Не требует отдельного приложения, VPN или CA-сертификатов.

## Установка через GBox (2 минуты)

1. Откройте на iPhone прямую ссылку [RezkaCDNSwitcher.dylib](https://github.com/nailiy/RezkaCDNSwitcher/releases/latest/download/RezkaCDNSwitcher.dylib) в Safari и нажмите **Загрузить**.
2. В **GBox** выберите ваш `HDRezka.ipa` → нажмите **Подписать (Sign)**.
3. В разделе **Внедрить библиотеку (Inject Dylib / Add Library)** добавьте скачанный `RezkaCDNSwitcher.dylib`.
4. Подпишите вашим сертификатом и нажмите **Установить**.
5. Откройте `HDRezka` → вкладка **Профиль** → синяя кнопка **`🌐 CDN`** в левом верхнем углу.
