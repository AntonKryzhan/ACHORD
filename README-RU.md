<div align="center">

# ACHORD

**Стереофонический VST3-процессор, написанный на DLM**

[Скачать](https://github.com/AntonKryzhan/ACHORD/releases) · [Язык DLM](https://github.com/AntonKryzhan/DLM) · [English](README.md)

<img src="docs/screenshots/main.png" alt="ACHORD — основной экран с заводскими настройками Default" width="900">

</div>

ACHORD — независимый проект **Антона ([Anton Kryzhan](https://github.com/AntonKryzhan))** для музыкального воспроизведения, наушников и творческой обработки стереосигнала. Вдохновлён эстетикой аппаратной Hi-End-аудиотехники: металлические панели, объёмные ручки и светящиеся индикаторы. Не является официальным продуктом Chord Electronics или точной копией физического ЦАП.

Плагин показывает возможности авторского [языка программирования DLM](https://github.com/AntonKryzhan/DLM). Звуковое ядро и весь интерфейс реализованы на DLM; тонкий адаптер на C отвечает за VST3 ABI, автоматизацию, загрузку состояния и интеграцию Win32. В исполняемом модуле нет зависимости от JUCE.

## Возможности

| Вкладка | Назначение |
| --- | --- |
| **MAIN** | Oversampling 2×–64×, FIR-реконструкция, окрашивание DAC, Pulse Array, фазовые режимы, crossfeed и одноламповый тракт. В секции TONE две стрелки показывают выходные уровни L/R после усиления и лимитера. Уровень измеряется каждые 5 мс, чтобы индикатор показывал короткие атаки и при большом буфере плеера. Калибровка 0 VU = −14 дБFS RMS. |
| **3-BAND** | Независимые Low/Mid/High каскады, LR4-кроссоверы, шесть моделей ламп, SE/Push-Pull, Drive, Bias, Sag, Wet, Full Rate/Fast Tubes. |
| **COLOR** | WTA Focus, Phase Motion, HF Tone, Pulse Color и выбор характера реконструкции. |
| **SOUNDSTAGE** | Адаптивная ширина, межушные задержки, ранние и рассеянные отражения. Detail подчёркивает атаки и затухания в стереополе, Center Focus удерживает устойчивые источники в центре. |
| **OUTPUT** | Уровень, автосогласование, lookahead peak limiter, пресеты и автономный анализ гармоник. |

| 3-BAND | COLOR |
| :---: | :---: |
| <img src="docs/screenshots/3-band.png" width="460" alt="ACHORD 3-BAND"> | <img src="docs/screenshots/color.png" width="460" alt="ACHORD COLOR"> |
| **SOUNDSTAGE** | **OUTPUT** |
| <img src="docs/screenshots/soundstage.png" width="460" alt="ACHORD SOUNDSTAGE"> | <img src="docs/screenshots/output.png" width="460" alt="ACHORD OUTPUT"> |

Скриншоты получены из реально скомпилированного редактора DLM с заводским пресетом Default.

## Настройки по умолчанию

Кнопка **OUTPUT → Reset to default** возвращает все 54 параметра текущего экземпляра к заводским значениям, включая настройки Live на вкладке SOUNDSTAGE. Сохранённые файлы пресетов остаются без изменений.

Для более широкой сцены в наушниках загрузи [Soundstage Wide](presets/soundstage-wide.chordpreset) через OUTPUT. Пресет оставляет остальные настройки заводскими. Width меняет сцену от узкой до широкой, Depth смещает баланс от ранних отражений к рассеянным. Для сравнения с исходным звуком этой ступени опусти Amount до нуля.

Все 54 заводских параметра встроены в исходники из [`default.chordpreset`](presets/default.chordpreset). Установлены Oversampling 64×, Fast Tubes 8×, трёхполосные лампы (12AX7/12AX7/6L6), Soundstage включён (Live · Amount 50%, Width 60%, Depth 70%, Detail 100%, Center Focus 50%), DAC 10-cell Array 11th (Mismatch 25%), выход −7,6 dB, limiter −1 dB. Прежний [`rock.chordpreset`](presets/rock.chordpreset) доступен отдельно. Пресеты и сохранённые проекты предыдущей версии совместимы. Идентификаторы VST3, ID параметров и формат `.chordpreset` сохранены. Старые состояния без части параметров сохраняют прежние значения отсутствующих полей.

## Скачать и установить

В [Releases](https://github.com/AntonKryzhan/ACHORD/releases) после успешной сборки доступны установщик `ACHORD-v0.1.7-windows-x86_64-Setup.exe`, универсальный ZIP и ZIP для x86-64-v3 (AVX2, FMA, BMI и остальные обязательные расширения v3). EXE — установщик, не аудиопроигрыватель. Для ручной установки скопируй **всю папку** `ACHORD.vst3` из ZIP в `C:\Program Files\Common Files\VST3\` и пересканируй плагины в хосте. DLM и GCC на компьютере слушателя не нужны. Удали прежний CHORD-like LIVE из путей сканирования, чтобы не было дублирующихся VST3 ID. Файлы установщика не подписаны цифровой подписью.

## Архитектура

Основной DSP — `src/live_core.dlm`; Soundstage — `src/chordlike/spatial.dlm`; редактор — `src/live_editor.dlm`; интеграция с хостом — `vst3/bridge.c`. Внутренние вычисления преимущественно F64, аудиообмен с VST3-хостом F32 stereo. Задержка 173 отсчёта. В горячем тракте используются новые SIMD-примитивы DLM, полифазная блочная фильтрация, стерео-Biquad и предварительно подготовленные таблицы. LTO/AVX2 применяются к DSP, оконный адаптер и редактор собираются консервативно.

В **3-BAND → Tube CPU Mode** можно выбрать **Fast tubes 8x** или **Fast tubes 16x**. В режиме Full rate лампы работают на частоте, выбранной на MAIN. Заводской пресет использует 8× для ламп и кроссоверов, а реконструкция и ЦАП работают на 64×. Частота ламп всегда ограничена значением Oversampling. Старые проекты сохраняют 16×, если в них был включён Fast Tubes. Для перехода на 8× достаточно сменить Tube CPU Mode.

## Сборка

Требуется [DLM v0.153.0-rc.1](https://github.com/AntonKryzhan/DLM/releases/tag/v0.153.0-rc.1) или совместимый новый SDK, MinGW-w64 GCC x64 и Python 3 x64. Распакуй SDK в `DLM-OUT` рядом с ACHORD или укажи его путь. GCC не входит в официальный SDK.

```powershell
$env:DLM_SDK = 'C:\DLM\DLM-OUT'
$env:CHORD_BUILD_CPU = 'x86-64-v3' # для универсальной сборки: auto
$env:CHORD_TEST_GUI = '1'
.\tools\build-monolithic-windows.cmd
```

Результат: `dist\vst3-windows-achord-avx2\ACHORD.vst3` (универсальный: `dist\vst3-windows-achord\ACHORD.vst3`). Сборщик открывает тестовое Win32-окно и проверяет все пять вкладок, а также внешние DLL-зависимости. Старые сборки не перезаписываются.

Для создания установщика и обоих ZIP установи [Inno Setup 6.3+](https://jrsoftware.org/isinfo.php):

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools\build-release-windows.ps1
```

Для уже собранных обоих вариантов добавь `-UseExistingBundles`. Результат в `release/`. Подробности архитектуры, тестов и Linux-разработки — в [README.md](README.md), фактические результаты проверок — в [docs/VALIDATION.md](docs/VALIDATION.md).

## Автор

Anton Kryzhan, автор ACHORD и языка DLM. [Репозиторий языка](https://github.com/AntonKryzhan/DLM). © 2026 Anton Kryzhan. Отдельная лицензия распространения исходного кода ACHORD пока не объявлена.

### Отрисовка GUI (v0.1.5)

DLM хранит статический список графических команд; нативный кэш использует тот же программный растеризатор DLM и пересчитывает только изменившиеся области. Таймер Win32 — 16 мс. `tools/prepare_editor.py` подключает адаптер к сгенерированному C-коду закреплённой версии SDK. При смене вкладки или размеров кэш пересоздаётся; предусмотрен исходный путь отрисовки. Каждая из 24 ручек и каждый из 9 фейдеров получили свой оттенок по мотивам палитры Hugo 2. С ростом значения ярче становятся и сама шкала, и ореол на металле. Параметры, пресеты и обработка звука сохранены.
