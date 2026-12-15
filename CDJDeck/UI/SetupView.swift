import SwiftUI

/// Setup: calibration, behaviour, and everything needed to see what the CDJ
/// is actually sending.
struct SetupView: View {
    @EnvironmentObject var model: DeckModel
    @EnvironmentObject var settings: Settings
    @Environment(\.theme) var t

    /// What each button on the unit does here.
    static let mapping: [(String, String)] = [
        ("PLAY / PAUSE", "старт и пауза"),
        ("CUE", "возврат к метке, удержание — прослушка, установка метки"),
        ("SEARCH ◄◄ ►►", "перемотка, пока держишь"),
        ("TRACK |◄◄", "в начало трека"),
        ("TRACK ►►|", "следующий трек из списка «Музыка»"),
        ("LOOP IN / OUT", "луп по рукам, с привязкой к сетке"),
        ("RELOOP / EXIT", "выход из лупа и возврат в него"),
        ("BEAT 2 / 4 / 8 / 16", "луп на столько битов"),
        ("BEAT SELECT", "длина эффекта: 1/8 … 8 битов"),
        ("MEMORY", "записать хот-кью в первую свободную ячейку"),
        ("CALL ◄ ►", "прыжок по хот-кью"),
        ("DELETE", "удалить ближайшую метку"),
        ("TIME MODE", "показывать остаток или пройденное"),
        ("TEMPO RANGE", "±6 → ±10 → ±16 → WIDE"),
        ("MASTER TEMPO", "держать тональность при смене темпа"),
        ("JOG MODE", "переключить VINYL и CDJ"),
        ("DIRECTION REV", "играть назад"),
        ("VINYL SPEED ADJUST", "время разгона и торможения блина"),
        ("INFO", "эффект, пока держишь кнопку"),
        ("TAG LIST", "следующий эффект"),
        ("TAG REMOVE", "включить и выключить SLIP"),
        ("BROWSE", "экран «Музыка»"),
        ("MENU", "экран «Настройки»"),
        ("BACK", "экран «Плеер»"),
        ("Крутилка выбора", "листать список треков"),
        ("Нажатие крутилки", "загрузить выбранный трек"),
        ("EJECT", "убрать трек из деки"),
    ]

    var body: some View {
        HStack(spacing: 12) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    group("ВИД") {
                        SegmentRow(options: [(0, "АВТО"), (1, "СВЕТЛАЯ"), (2, "ТЁМНАЯ")],
                                   selected: settings.theme, height: 36) { settings.theme = $0 }
                        SegmentRow(options: [(0, "ОФОРМЛЕНИЕ CDJ"), (1, "NOTHING")],
                                   selected: settings.themeStyle, color: t.orange, height: 36) {
                            settings.themeStyle = $0
                        }
                        HStack(spacing: 8) {
                            Circle().fill(Font.ownFaces ? t.green : t.dim.opacity(0.5))
                                .frame(width: 8, height: 8)
                            Text(Font.ownFaces ? "ШРИФТЫ МАКЕТА НА МЕСТЕ: DOTO НА ЧИСЛА, SPACE MONO НА ВОЛНУ"
                                               : "ШРИФТЫ МАКЕТА НЕ ЗАГРУЗИЛИСЬ, СТОЯТ СИСТЕМНЫЕ")
                                .font(.ui(10, .medium)).foregroundColor(t.dim)
                                .lineLimit(1).minimumScaleFactor(0.7)
                        }
                        Text("NOTHING — чёрно-белое оформление с красным акцентом и широкими подписями, по канве дизайна. Светлая и тёмная переключаются тем же рядом выше.")
                            .font(.ui(11)).foregroundColor(t.dim).fixedSize(horizontal: false, vertical: true)
                    }

                    group("ВОЛНА") {
                        SegmentRow(options: [(0, "ПРОЩЕ"), (1, "СРЕДНЕ"), (2, "ПОДРОБНО")],
                                   selected: settings.waveDetail, color: t.cyan, height: 36) {
                            settings.waveDetail = $0
                        }
                        Text("«Проще» — шире столбики и меньше работы на кадр: волна едет ровнее. «Подробно» показывает отдельные удары, но плотнее.")
                            .font(.ui(11)).foregroundColor(t.dim).fixedSize(horizontal: false, vertical: true)
                        SegmentRow(options: [(4, "КВАДРАТ = 4 ТАКТА"), (8, "8 ТАКТОВ")],
                                   selected: settings.squareBars, color: t.lime, height: 36) {
                            settings.squareBars = $0
                        }
                        Text("Под волной полоса битов: точка — четверть, квадратик — такт, большой квадрат с номером — начало квадрата. Чётные квадраты подсвечены фоном.")
                            .font(.ui(11)).foregroundColor(t.dim).fixedSize(horizontal: false, vertical: true)
                    }

                    group("ДЖОГ") {
                        SegmentRow(options: [(0, "VINYL: касание скретчит"), (1, "CDJ: только подталкивание")],
                                   selected: settings.jogMode, color: t.cyan, height: 36) {
                            settings.jogMode = $0
                        }
                        SettingToggle(title: "Инвертировать касание",
                                      hint: "Нужно только если индикатор «КАСАНИЕ С CDJ» горит, когда руки на блине нет. По записи с вашего CDJ сенсор обычный, так что по умолчанию выключено: с включённым дека не поедет.",
                                      value: $settings.touchInverted)
                        HStack(spacing: 8) {
                            indicator("КАСАНИЕ С CDJ", on: model.touchReported, color: t.purple)
                            indicator("СКРЕТЧ В ДЕКЕ", on: model.touched, color: t.orange)
                        }
                        HStack(spacing: 6) {
                            Text("РАЗГОН И ТОРМОЖЕНИЕ БЛИНА").font(.ui(10)).tracking(0.5)
                            Spacer(minLength: 0)
                            Text(String(format: "%.2f с", model.vinylRamp)).font(.mono(12))
                        }
                        .padding(.horizontal, 10)
                        .frame(height: 34)
                        .card(radius: 10, fill: t.inset)
                        Text("Значение приходит с ручки VINYL SPEED ADJUST на CDJ. Если старт и стоп вялые — крутите её влево.")
                            .font(.ui(11)).foregroundColor(t.dim).fixedSize(horizontal: false, vertical: true)
                        SettingSlider(title: "Калибровка скорости блина",
                                      hint: "Крутите блин в режиме VINYL и двигайте ползунок, пока скретч не совпадёт с рукой.",
                                      range: 2...20, format: { String(format: "%.1f", $0) },
                                      value: $settings.jogNormal)
                        SettingSlider(title: "Сила подталкивания",
                                      hint: "Насколько сильно край блина тянет трек вперёд и назад.",
                                      range: 0.02...0.4, format: { String(format: "%.0f%%", $0 * 100) },
                                      value: $settings.bendStrength)
                    }

                    group("ИГРА") {
                        SettingToggle(title: "Привязка к сетке",
                                      hint: "Метки и лупы встают ровно на бит.",
                                      value: $settings.quantize)
                        SettingToggle(title: "MASTER TEMPO",
                                      hint: "Тональность не плывёт при смене темпа. Добавляет небольшую задержку: для скретча лучше выключить.",
                                      value: $settings.masterTempo)
                        SettingToggle(title: "Считать BPM при загрузке",
                                      hint: "Без сетки не работают бит-лупы и привязка эффектов к темпу.",
                                      value: $settings.autoAnalyse)
                        SettingToggle(title: "SLIP при загрузке трека", value: $settings.slipOnLoad)
                        SettingToggle(title: "Метка на начало трека", value: $settings.cueOnLoad)
                        SettingSlider(title: "Темп без сетки",
                                      hint: "Из этого значения эффекты берут длину бита, если сетки нет. Можно задать кнопкой «ТАП BPM».",
                                      range: 60...200, step: 0.5,
                                      format: { String(format: "%.1f", $0) },
                                      value: $settings.fallbackBPM)
                    }

                    group("ЗВУК") {
                        HStack {
                            Text("Выход").font(.ui(13)).foregroundColor(t.dim)
                            Spacer()
                            Text(model.audioRoute).font(.mono(12)).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        if !model.audioNote.isEmpty {
                            Text("Звук пересобран: \(model.audioNote)")
                                .font(.ui(11)).foregroundColor(t.dim)
                        }
                        PadButton(title: "ПЕРЕЗАПУСТИТЬ ЗВУК", height: 40) {
                            model.restartAudio("вручную")
                        }
                        Text("Приложение само пересобирает звук, когда меняется выход: наушники в разъёме меняют и выход, и частоту. Кнопка — на случай, если звук всё равно пропал.")
                            .font(.ui(11)).foregroundColor(t.dim).fixedSize(horizontal: false, vertical: true)
                        SettingSlider(title: "Буфер звука",
                                      hint: "Меньше буфер — быстрее реакция на джог, но выше шанс щелчков. Применяется при следующем запуске приложения.",
                                      range: 2...12, step: 1,
                                      format: { String(format: "%.0f мс", $0) },
                                      value: $settings.bufferMillis)
                        SettingToggle(title: "Не гасить экран",
                                      hint: "Пока приложение открыто, iPad не уходит в сон.",
                                      value: $settings.keepAwake)
                    }

                    group("СЕТКА ТРЕКА") {
                        HStack(spacing: 6) {
                            PadButton(title: "◄ 10 мс", height: 36) { model.nudgeGrid(seconds: -0.01) }
                            PadButton(title: "10 мс ►", height: 36) { model.nudgeGrid(seconds: 0.01) }
                            PadButton(title: "ПЕРЕСЧИТАТЬ", height: 36) { model.analyseAgain() }
                        }
                        HStack(spacing: 6) {
                            PadButton(title: "÷2", height: 32) { model.setBPM(model.bpm / 2) }
                            PadButton(title: "×2", height: 32) { model.setBPM(model.bpm * 2) }
                            PadButton(title: "−0.1", height: 32) { model.setBPM(model.bpm - 0.1) }
                            PadButton(title: "+0.1", height: 32) { model.setBPM(model.bpm + 0.1) }
                        }
                        Text(model.bpm > 0
                             ? String(format: "Сейчас: %.2f BPM, уверенность %.0f%%", model.bpm, model.bpmConfidence * 100)
                             : "Трек не разобран: сетки нет")
                            .font(.ui(11, .medium)).foregroundColor(t.dim)
                    }
                }
                .padding(.trailing, 4)
            }
            .panel()

            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(text: "CDJ", trailing: model.devices.first ?? "не подключён")
                Text(model.lastMIDI).font(.mono(12)).foregroundColor(t.accentText).lineLimit(1)
                ScrollView {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(Array(model.midiLog.enumerated()), id: \.offset) { _, line in
                            Text(line).font(.mono(11)).foregroundColor(t.dim).lineLimit(1)
                        }
                        if model.midiLog.isEmpty {
                            Text("Нажмите что-нибудь на CDJ: сообщения появятся здесь.")
                                .font(.ui(12, .medium)).foregroundColor(t.dim)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: 150)
                .padding(8)
                .card(radius: 12, fill: t.inset)

                SectionTitle(text: "КНОПКИ CDJ", trailing: nil)
                ScrollView {
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(Array(Self.mapping.enumerated()), id: \.offset) { _, pair in
                            HStack(alignment: .top, spacing: 8) {
                                Text(pair.0).font(.ui(11)).frame(width: 128, alignment: .leading)
                                Text(pair.1).font(.ui(11, .medium)).foregroundColor(t.dim)
                                    .fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 0)
                            }
                        }
                        Divider().padding(.vertical, 4)
                        Text("Apple Music по подписке играть нельзя: такие треки закрыты DRM, и система не даёт приложениям их звук. Работает всё, что лежит на iPad как файл: синхронизированное с компьютера, купленное в iTunes Store, скачанное в «Файлы».")
                            .font(.ui(11, .medium)).foregroundColor(t.dim)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("Трек целиком держится в памяти, поэтому длиннее 20 минут не грузится.")
                            .font(.ui(11, .medium)).foregroundColor(t.dim)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .frame(width: 340)
            .panel()
        }
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionTitle(text: title, trailing: nil)
            content()
        }
    }

    private func indicator(_ title: String, on: Bool, color: Color) -> some View {
        HStack(spacing: 6) {
            Circle().fill(on ? color : t.dim.opacity(0.3)).frame(width: 9, height: 9)
                .overlay(Circle().stroke(t.line, lineWidth: 1))
            Text(title).font(.ui(10)).tracking(0.5)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .frame(height: 34)
        .card(radius: 10, fill: t.inset)
    }
}
