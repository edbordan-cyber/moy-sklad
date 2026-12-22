# ARCHITECTURE.md — карта проекта «Мой склад»

Оффлайн Flutter-приложение учёта склада и производства. Все данные, фото и звуки
хранятся только на устройстве. Точка входа: `lib/main.dart` → `MoySkladApp`
(ChangeNotifierProvider с `AppStore`, загрузка данных до `runApp`).

## Дерево `lib/`

```text
lib/
├── main.dart                     # Точка входа, MaterialApp, фон, SnowOverlay
├── theme.dart                    # 8 дизайнерских тем, AppTheme / AppThemeCard, палитра
├── utils.dart                    # newId, fmt, money, parseDouble, parseTags, даты
├── assets/sounds/                # alarm.wav, ringtone.wav, notification.wav
├── data/
│   ├── app_database.dart         # Единственная точка доступа к SQLite (moy_sklad.db), v13
│   └── app_store.dart            # AppStore (ChangeNotifier): состояние и бизнес-логика
├── models/
│   ├── app_settings.dart         # AppSettings, RingtoneKind, параметры снегопада/тем
│   ├── material_category.dart    # Категория материалов
│   ├── material_item.dart        # Материал на общем складе
│   ├── product.dart              # Product, ProductComponent, ProductWorkItem
│   ├── product_category.dart     # Папка каталога (дерево через parentId)
│   ├── production_record.dart    # Факт производства + ConsumptionItem
│   └── order_item.dart           # Позиция «Готово к отгрузке», статусы оплаты/наличия
├── services/
│   ├── alert_controller.dart     # Глобальный контроллер оповещений (диалог + навигатор)
│   ├── sound_service.dart        # audioplayers: системные звуки и свой файл
│   ├── photo_service.dart        # Внутренние папки фото/звуков, очистка неиспользуемых
│   ├── download_channel.dart     # MethodChannel com.antigem.moysklad/download (MediaStore)
│   ├── backup_service.dart       # ZIP-бэкап БД + фото + звуков и восстановление
│   └── report_service.dart       # Выписки XLSX (excel) и DOCX (OOXML через archive)
└── ui/
    ├── app_shell.dart            # Нижняя навигация по 6 разделам + обработка «Назад»
    ├── warehouse_screen.dart     # «Склад»: вкладки «Изделия» и «Склад материалов»
    ├── catalog_screen.dart       # «Каталог изделий»: папки, поиск, привязки, удаление
    ├── catalog_stock_picker_dialog.dart # Выбор существующих позиций со склада в папку
    ├── product_detail_screen.dart# Карточка изделия: фото, финансы, производство/списание
    ├── product_editor_screen.dart# Создание/редактирование изделия (до 10 фото/компонентов)
    ├── product_category_editor.dart # Форма папки каталога (иконка, цвет, фото)
    ├── product_helpers.dart      # Расчёт нехватки компонентов (findShortages)
    ├── material_editor_sheet.dart# Форма материала
    ├── material_category_editor.dart # Форма категории материалов
    ├── history_screen.dart       # История операций, возврат на склад
    ├── orders_screen.dart        # «Готово к отгрузке», оплаты и статусы
    ├── reports_screen.dart       # Периоды, формирование XLSX/DOCX, «Поделиться»
    ├── settings_screen.dart      # Темы, градиент, звук, совместимость, снегопад, бэкап
    ├── photo_carousel.dart       # Карусель и полноэкранный просмотр фото
    ├── snow_overlay.dart         # Анимация снежинок (IgnorePointer)
    ├── folder_icon.dart          # Набор иконок папок каталога
    ├── glass.dart                # Формы плиток иконок (squircle/circle/hexagon)
    ├── card_move_menu.dart       # Контекстное меню карточки склада
    ├── widgets.dart              # SectionTitle, EmptyState, NumberField, confirmAction, StoredImage
    └── settings_screen.dart.bak  # Архивная копия (не подключается)
```

## Ответственность слоёв

- **`data/app_database.dart`** — SQLite `moy_sklad.db`, мягкие аддитивные миграции до
  `schemaVersion = 13` (без потери данных): `products`, `materials`, `components`,
  `work_items`, `photos`, `product_categories`, `product_category_links`,
  `material_folder_links`, `material_categories`, `production_records`,
  `production_consumption`, `order_items`, `app_settings`. CRUD, производство,
  списание, сортировка, чтение/запись настроек.
- **`data/app_store.dart`** — единый источник состояния: `reload()`, CRUD-обёртки,
  расчёты остатков/прибыли/нехваток, связи изделий и материалов с папками каталога,
  уведомление UI через `notifyListeners()`.
- **Связи каталог ↔ склад:** изделие привязывается к папке через
  `Product.compatibleCategoryIds` (`product_category_links` + CSV `compat_category_ids`),
  материал — через таблицу `material_folder_links`. Удаление из папки убирает только
  ссылку; карточка, остатки и другие привязки сохраняются.
- **`services/`**:
  - `backup_service.dart` — ZIP `MoySklad_Backup_ДД_ММ_ГГГГ_ЧЧ_ММ.zip` в «Загрузки»
    (БД + `photos` + `material_photos` + `category_photos` + `sounds`), восстановление
    с заменой БД и переоткрытием;
  - `report_service.dart` — отчёты XLSX/DOCX в «Загрузки» + `share_plus`;
  - `download_channel.dart` — сохранение файлов через Kotlin MediaStore (Android 10+);
  - `photo_service.dart` — внутренние каталоги фото/звуков и очистка осиротевших файлов;
  - `alert_controller.dart` + `sound_service.dart` — диалог оповещения о низких остатках
    и звук (встроенный или выбранный файл).
- **`ui/app_shell.dart`** — 6 разделов: Склад, Каталог, История, Готово к отгрузке,
  Отчёты, Настройки.

## Ключевые зависимости (`pubspec.yaml`)

| Пакет | Назначение |
|---|---|
| `sqflite 2.4.7`, `path 1.9.1`, `path_provider 2.1.6` | Локальная БД и пути к файлам |
| `provider 6.1.6` | Состояние `AppStore` |
| `image_picker 1.2.4`, `file_picker 13.6.3` | Фото и выбор звукового файла |
| `audioplayers 6.8.1` | Оповещения звуком |
| `share_plus 13.3.1` | «Поделиться» отчётами и бэкапом |
| `archive 3.6.1` | ZIP-бэкап и генерация DOCX (OOXML) |
| `excel 4.0.6`, `intl 0.20.3` | XLSX-отчёты и форматирование дат |
| `flutter_localizations` | Русская локаль |

Dart SDK `>=3.12.0 <4.0.0`, Material 3, package `com.antigem.moy_sklad`.

## Сборка

Локального Flutter SDK на хосте нет; сборка выполняется GitHub Actions
(`.github/workflows/android-apk.yml`, Flutter `3.50.3`, `flutter analyze lib/`
+ `flutter build apk --debug`), артефакт `moy-sklad-android-apk` / `app-debug.apk`.
Также доступен `~/agent_core/tools/smart_build.sh [--cloud]`.
