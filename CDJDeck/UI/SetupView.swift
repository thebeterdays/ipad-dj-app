import SwiftUI

/// Настройки: нумерованные карточки в две колонки, как в макете. Строка —
/// подпись слева, управление справа; пояснение мелким шрифтом под подписью.
struct SetupView: View {
    @EnvironmentObject var model: DeckModel
    @EnvironmentObject var settings: Settings
    @Environment(\.theme) var t

    /// Что какая кнопка аппарата делает здесь.
    static let mapping: [(String, String)] = [
        ("PLAY / PAUSE", "старт и пауза"),
        ("CUE", "возврат к метке, удержание — прослушка, установка метки"),
        ("SEARCH << >>", "перемотка, пока держишь"),
        ("TRACK |<<", "в начало трека"),
        ("TRACK >>|", "следующий трек из списка «Музыка»"),
        ("LOOP IN / OUT", "луп по рукам, с привязкой к сетке"),
        ("RELOOP / EXIT", "выход из лупа и возврат в него"),
        ("BEAT 2 / 4 / 8 / 16", "луп на столько битов"),
        ("BEAT SELECT", "длина эффекта: 1/8 … 8 битов"),
        ("MEMORY", "записать хот-кью в первую свободную ячейку"),
        ("CALL < >", "прыжок по хот-кью"),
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
        VStack(spacing: 16) {
            PageHead(label: "настройки", title: "Настройки",
                     note: Font.ownFaces ? "шрифт макета на месте" : "шрифт макета не загрузился") {
                PillButton(title: "перезапустить звук") { model.restartAudio("вручную") }
                    .frame(width: 230)
            }
            ScrollView {
                HStack(alignment: .top, spacing: 14) {
                    VStack(spacing: 14) {
                        connection
                        audio
                        display
                    }
                    VStack(spacing: 14) {
                        jog
                        play
                        grid
                        buttons
                    }
                }
                .padding(.bottom, 8)
            }
        }
    }

    // MARK: 01 · связь

    private var connection: some View {
        Card(number: "01", title: "связь с cdj-850",
             note: model.devices.first ?? "не подключён") {
            KitRow(title: "Состояние",
                   note: model.devices.isEmpty ? "воткните USB-кабель в iPad через переходник"
                                              : "пульт на связи") {
                HStack(spacing: 8) {
                    StateDot(on: !model.devices.isEmpty)
                    Label11(text: model.devices.isEmpty ? "нет" : "есть", color: t.text)
                }
            }
            KitRow(title: "Последнее сообщение",
 note: model.lastMIDI.isEmpty ? "—" : model.lastMIDI) {
                EmptyView()
            }
            VStack(alignment: .leading, spacing: 3) {
                ForEach(Array(model.midiLog.prefix(6).enumerated()), id: \.offset) { _, line in
                    Text(line).font(.ui(10)).foregroundColor(t.dim).lineLimit(1)
                }
                if model.midiLog.isEmpty {
                    Text("Нажмите что-нибудь на CDJ — сообщения появятся здесь.")
                        .font(.ui(11)).foregroundColor(t.dim)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 8).fill(t.inset))
            .padding(.top, 10)
        }
    }

    // MARK: 02 · звук

    private var audio: some View {
        Card(number: "02", title: "звук", note: model.audioRoute) {
            KitRow(title: "Выход",
                   note: model.audioNote.isEmpty ? "наушники в разъёме — сигнал на микшер"
                                                : "пересобран: \(model.audioNote)") {
                Label11(text: model.audioRoute, color: t.text)
            }
            KitRow(title: "Буфер звука",
                   note: "меньше — быстрее отклик джога, выше шанс щелчков; применится при следующем запуске") {
                Stepper11(value: settings.bufferMillis, unit: "мс",
                          back: { settings.bufferMillis = max(2, settings.bufferMillis - 1) },
                          next: { settings.bufferMillis = min(12, settings.bufferMillis + 1) })
            }
            KitRow(title: "Не гасить экран",
 note: "пока приложение открыто, iPad не уснёт") {
                Switcher(on: settings.keepAwake) { settings.keepAwake.toggle() }
            }
        }
    }

    // MARK: 03 · вид

    private var display: some View {
        Card(number: "03", title: "вид", note: settings.theme == 0 ? "авто" : (settings.theme == 1 ? "светлая" : "тёмная")) {
            KitRow(title: "Тема",
 note: "светлая и тёмная по макету Nothing") {
                Pills(options: [(0, "АВТО"), (1, "СВЕТ"), (2, "ТЬМА")],
                      selected: settings.theme, height: 30, minWidth: 54) { settings.theme = $0 }
            }
            KitRow(title: "Рисунок волны",
 note: "точки — как в макете; полосы делят звук на низ, середину и верх") {
                Pills(options: [(0, "ТОЧКИ"), (1, "СПЛОШНАЯ"), (2, "3 ПОЛОСЫ")],
                      selected: settings.waveStyle, height: 30, minWidth: 62) {
                    settings.waveStyle = $0
                }
            }
            KitRow(title: "Детальность",
 note: "шире столбики — ровнее ход волны") {
                Pills(options: [(0, "ПРОЩЕ"), (1, "СРЕДНЕ"), (2, "ПОДРОБНО")],
                      selected: settings.waveDetail, height: 30, minWidth: 58) {
                    settings.waveDetail = $0
                }
            }
            KitRow(title: "Квадрат сетки",
 note: "сколько тактов в большом квадрате") {
                Pills(options: [(4, "4"), (8, "8")], selected: settings.squareBars,
                      height: 30, minWidth: 40) { settings.squareBars = $0 }
            }
            KitRow(title: "Позиция бегунка",
                   note: String(format: "%.0f%% ширины слева", settings.playheadAt * 100)) {
                SegSlider(value: settings.playheadAt, range: 0.15...0.5, steps: 8) {
                    settings.playheadAt = $0
                }
                .frame(width: 150)
            }
            KitRow(title: "Номера тактов",
 note: "цифры над волной") {
                Switcher(on: settings.barNumbers) { settings.barNumbers.toggle() }
            }
        }
    }

    // MARK: 04 · джог

    private var jog: some View {
        Card(number: "04", title: "джог", note: String(format: "разгон %.2f с", model.vinylRamp)) {
            KitRow(title: "Режим блина",
 note: "VINYL — касание скретчит, CDJ — только подталкивание") {
                Pills(options: [(0, "VINYL"), (1, "CDJ")], selected: settings.jogMode,
                      height: 30, minWidth: 54) { settings.jogMode = $0 }
            }
            KitRow(title: "Инвертировать касание",
                   note: "только если индикатор горит без руки на блине") {
                Switcher(on: settings.touchInverted) { settings.touchInverted.toggle() }
            }
            KitRow(title: "Сейчас на блине",
 note: "слева — сигнал с CDJ, справа — что делает дека") {
                HStack(spacing: 12) {
                    HStack(spacing: 6) {
                        StateDot(on: model.touchReported, color: t.accent)
                        Label11(text: "cdj")
                    }
                    HStack(spacing: 6) {
                        StateDot(on: model.touched, color: t.accent)
                        Label11(text: "дека")
                    }
                }
            }
            KitRow(title: "Калибровка скорости",
                   note: "крутите блин в VINYL и двигайте шкалу, пока скретч не совпадёт с рукой") {
                SegSlider(value: settings.jogNormal, range: 2...20, steps: 10) {
                    settings.jogNormal = $0
                }
                .frame(width: 150)
            }
            KitRow(title: "Сила подталкивания",
                   note: String(format: "%.0f%% — насколько край блина тянет трек", settings.bendStrength * 100)) {
                SegSlider(value: settings.bendStrength, range: 0.02...0.4, steps: 10) {
                    settings.bendStrength = $0
                }
                .frame(width: 150)
            }
        }
    }

    // MARK: 05 · игра

    private var play: some View {
        Card(number: "05", title: "игра", note: settings.quantize ? "по сетке" : "свободно") {
            KitRow(title: "Привязка к сетке",
 note: "метки и лупы встают ровно на бит") {
                Switcher(on: settings.quantize) { settings.quantize.toggle() }
            }
            KitRow(title: "MASTER TEMPO",
                   note: "тональность не плывёт; добавляет задержку — для скретча лучше выключить") {
                Switcher(on: settings.masterTempo) { settings.masterTempo.toggle() }
            }
            KitRow(title: "Считать BPM при загрузке",
                   note: "без сетки не работают бит-лупы и привязка эффектов") {
                Switcher(on: settings.autoAnalyse) { settings.autoAnalyse.toggle() }
            }
            KitRow(title: "SLIP при загрузке",
 note: nil) {
                Switcher(on: settings.slipOnLoad) { settings.slipOnLoad.toggle() }
            }
            KitRow(title: "Метка на начало трека",
 note: nil) {
                Switcher(on: settings.cueOnLoad) { settings.cueOnLoad.toggle() }
            }
            KitRow(title: "Темп без сетки",
                   note: "отсюда эффекты берут длину бита, если сетки нет") {
                Stepper11(value: settings.fallbackBPM, unit: "bpm",
                          back: { settings.fallbackBPM = max(60, settings.fallbackBPM - 0.5) },
                          next: { settings.fallbackBPM = min(200, settings.fallbackBPM + 0.5) })
            }
        }
    }

    // MARK: 06 · сетка трека

    private var grid: some View {
        Card(number: "06", title: "сетка трека",
             note: model.bpm > 0 ? String(format: "%.2f bpm", model.bpm) : "нет сетки") {
            KitRow(title: "Сдвинуть сетку",
 note: "если удары идут мимо линий") {
                HStack(spacing: 6) {
                    PillButton(title: "<< 10мс") { model.nudgeGrid(seconds: -0.01) }
                    PillButton(title: "10мс >>") { model.nudgeGrid(seconds: 0.01) }
                }
            }
            KitRow(title: "Темп",
 note: model.bpm > 0
                   ? String(format: "уверенность %.0f%%", model.bpmConfidence * 100)
                   : "трек не разобран") {
                HStack(spacing: 6) {
                    PillButton(title: "/2") { model.setBPM(model.bpm / 2) }
                    PillButton(title: "x2") { model.setBPM(model.bpm * 2) }
                    PillButton(title: "-0.1") { model.setBPM(model.bpm - 0.1) }
                    PillButton(title: "+0.1") { model.setBPM(model.bpm + 0.1) }
                }
            }
            KitRow(title: "Пересчитать",
 note: "разобрать трек заново") {
                PillButton(title: "пересчитать", filled: true) { model.analyseAgain() }
            }
        }
    }

    // MARK: 07 · кнопки

    private var buttons: some View {
        Card(number: "07", title: "кнопки cdj", note: "\(Self.mapping.count)") {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(Self.mapping.enumerated()), id: \.offset) { index, pair in
                    HStack(alignment: .top, spacing: 10) {
                        Text(pair.0).font(.ui(11, .medium))
                            .frame(width: 136, alignment: .leading)
                        Text(pair.1).font(.ui(11)).foregroundColor(t.dim)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 7)
                    .rowDivider(index != 0)
                }
            }
            Text("Apple Music по подписке играть нельзя: такие треки закрыты DRM. Работает всё, что лежит на iPad файлом. Трек целиком держится в памяти, поэтому длиннее 20 минут не грузится.")
                .font(.ui(11)).foregroundColor(t.dim)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
        }
    }
}

/// Карточка настроек: номер, заголовок и значение справа в шапке.
struct Card<Content: View>: View {
    @Environment(\.theme) var t
    let number: String
    let title: String
    var note: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Label11(text: "\(number) · \(title)", color: t.strong)
                Spacer(minLength: 0)
                if let note { Label11(text: note) }
            }
            .frame(height: 24)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(16)
    }
}

/// Значение со стрелками: мельче ползунка и точнее пальцем.
struct Stepper11: View {
    @Environment(\.theme) var t
    let value: Double
    let unit: String
    let back: () -> Void
    let next: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            arrow("minus", action: back)
            DotNumber(text: String(format: value < 20 ? "%.0f" : "%.1f", value), pitch: 3.0)
            Label11(text: unit)
            arrow("plus", action: next)
        }
    }

    private func arrow(_ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .bold))
                .frame(width: 30, height: 30)
                .foregroundColor(t.text)
                .overlay(Circle().stroke(t.edge, lineWidth: 1))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
    }
}
