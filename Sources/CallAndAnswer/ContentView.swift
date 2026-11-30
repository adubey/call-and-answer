import SwiftUI

/// View-local state. (A plain ObservableObject rather than @State, because the
/// SwiftUI macro plugin isn't available with only the Command Line Tools installed.)
final class ViewState: ObservableObject {
    @Published var selection: Song.ID? = Songs.playable[1].id
    @Published var maxNotes = 2
    @Published var speed = 0.85      // higher = faster; note interval = 1.45 - speed
}

struct ContentView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var trainer: Trainer
    @StateObject private var vs = ViewState()

    private var selectedSong: Song? { Songs.all.first { $0.id == vs.selection } }

    var body: some View {
        HStack(spacing: 0) {
            List(Songs.all, selection: $vs.selection) { song in
                Text(song.id == Songs.freePlayID ? "🎹 " + song.title : song.title)
                    .font(.title3).padding(.vertical, 5)
            }
            .frame(width: 270)

            VStack(spacing: 22) {
                Text(trainer.song?.title ?? selectedSong?.title ?? "")
                    .font(.largeTitle.weight(.semibold))
                    .multilineTextAlignment(.center)

                padRow

                VStack(spacing: 8) {
                    Text(trainer.message).font(.title).frame(height: 40)
                    if !trainer.isFreePlay && (trainer.isRunning || trainer.phraseIndex > 0) {
                        ProgressView(value: Double(min(trainer.phraseIndex, trainer.phraseCount)),
                                     total: Double(max(trainer.phraseCount, 1)))
                            .frame(width: 300)
                        Text("Part \(min(trainer.phraseIndex + 1, trainer.phraseCount)) of \(trainer.phraseCount)")
                            .foregroundStyle(.secondary)
                    }
                }

                HStack(spacing: 16) {
                    Button {
                        if let s = selectedSong { trainer.start(s) }
                    } label: {
                        Label(trainer.isRunning ? "Restart" : "Start", systemImage: "play.fill")
                            .font(.title2).padding(.horizontal, 12).padding(.vertical, 4)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(selectedSong == nil || vs.selection == Songs.freePlayID)

                    Button {
                        trainer.stop()
                    } label: {
                        Label("Stop", systemImage: "stop.fill")
                            .font(.title2).padding(.horizontal, 12).padding(.vertical, 4)
                    }
                    .disabled(!trainer.isRunning)
                }
                .opacity(vs.selection == Songs.freePlayID ? 0.35 : 1)

                Spacer(minLength: 0)

                HStack(spacing: 10) {
                    Text("Notes at a time").foregroundStyle(.secondary)
                    Picker("", selection: $vs.maxNotes) {
                        ForEach(2...4, id: \.self) { Text("\($0)").tag($0) }
                    }
                    .pickerStyle(.segmented).labelsHidden().frame(width: 130)
                    .onChange(of: vs.maxNotes) { trainer.maxNotes = $0; if trainer.isRunning { trainer.stop() } }
                }
                HStack(spacing: 14) {
                    Text("Slow").foregroundStyle(.secondary)
                    Slider(value: $vs.speed, in: 0.35...1.1).frame(width: 160)
                        .onChange(of: vs.speed) { trainer.noteInterval = 1.45 - $0 }
                    Text("Fast").foregroundStyle(.secondary)
                    Button("Show pad colors") { model.showAllPads(lit: true) }
                }
                HStack(spacing: 6) {
                    Circle().fill(model.controllerConnected ? Color.green : Color.orange).frame(width: 9, height: 9)
                    Text(model.controllerStatus).font(.callout).foregroundStyle(.secondary)
                }
            }
            .padding(28)
            .frame(minWidth: 780, maxWidth: .infinity)
        }
        .frame(minHeight: 620)
        .onChange(of: vs.selection) { id in
            if id == Songs.freePlayID {
                trainer.startFreePlay()
            } else if trainer.isRunning || trainer.isFreePlay {
                trainer.stop()
            }
        }
        .onAppear {
            trainer.noteInterval = 1.45 - vs.speed
            trainer.maxNotes = vs.maxNotes
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    private var padRow: some View {
        VStack(spacing: 10) {
            ForEach([0, 1], id: \.self) { row in
                HStack(spacing: 12) {
                    ForEach(1...8, id: \.self) { d in
                        let lit = model.litPads.contains(PadKey(row: row, degree: d))
                        Button { trainer.handlePress(d, row: row) } label: {
                            VStack(spacing: 2) {
                                Text(Pads.noteNames[d - 1]).font(.title2.weight(.bold))
                                Text(Pads.colorNames[d - 1]).font(.caption2)
                            }
                            .foregroundStyle(lit ? Color.white : Color.gray)
                            .frame(width: 70, height: 70)
                            .background(RoundedRectangle(cornerRadius: 12)
                                .fill(lit ? Pads.screenColors[d - 1] : Color.gray.opacity(0.25)))
                        }
                        .buttonStyle(.plain)
                    }
                    Text(Pads.rowNames[row]).font(.caption).foregroundStyle(.secondary)
                        .frame(width: 70, alignment: .leading)
                }
            }
        }
        .animation(.easeOut(duration: 0.08), value: model.litPads)
    }
}
