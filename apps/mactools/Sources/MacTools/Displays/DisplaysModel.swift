import SwiftUI

final class DisplaysModel: ObservableObject {
    @Published private(set) var displays: [DDCDisplay] = []
    @Published private(set) var selectedID: String?
    @Published private(set) var brightness: Int?
    @Published private(set) var activeInput: DDCInput?
    @Published private(set) var busy = false
    @Published private(set) var status = ""

    var selected: DDCDisplay? { displays.first { $0.id == selectedID } }

    private let ddc = DisplayDDC()

    func refresh() {
        let previousID = selectedID
        perform {
            let displays = try self.ddc.displays()
            let display = displays.first(where: { $0.id == previousID }) ?? displays.first
            let settings = display.map(self.readSettings)
            return { model in
                model.displays = displays
                model.selectedID = display?.id
                model.apply(settings)
            }
        }
    }

    func select(_ id: String) {
        guard let display = displays.first(where: { $0.id == id }), id != selectedID else { return }
        perform {
            let settings = self.readSettings(for: display)
            return { model in
                model.selectedID = id
                model.apply(settings)
            }
        }
    }

    private func readSettings(for display: DDCDisplay) -> (brightness: Int?, input: DDCInput?) {
        let brightness = try? ddc.read("luminance", on: display)
        let input = display.inputs.isEmpty ? nil : try? ddc.read("input", on: display)
        return (brightness, input.flatMap(DDCInput.init(rawValue:)))
    }

    private func apply(_ settings: (brightness: Int?, input: DDCInput?)?) {
        brightness = settings?.brightness
        activeInput = settings?.input
        if settings == nil {
            status = "Connect a DDC/CI display, then refresh."
        } else if brightness == nil && activeInput == nil {
            status = DisplayDDC.Failure.communication.localizedDescription
        }
    }

    func setBrightness(_ value: Int) {
        guard let display = selected, let brightness, value != brightness else { return }
        perform {
            try self.ddc.write(value, to: "luminance", on: display)
            // Give the monitor time to apply a DDC write before reading it back.
            Thread.sleep(forTimeInterval: 0.15)
            let actual = try self.ddc.read("luminance", on: display)
            return { model in
                model.brightness = actual
                if actual != value { model.status = "The display kept brightness at \(actual)%." }
            }
        }
    }

    func switchInput(to input: DDCInput) {
        guard let display = selected, display.inputs.contains(input), input != activeInput else { return }
        perform {
            try self.ddc.write(input.rawValue, to: "input", on: display)
            return { model in
                model.brightness = nil
                model.activeInput = nil
                model.status = "Switch to \(input.name) requested. Use the monitor’s input button to return to the Mac, then refresh."
            }
        }
    }

    private func perform(_ work: @escaping () throws -> (DisplaysModel) -> Void) {
        guard !busy else { return }
        busy = true
        status = ""
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result { try work() }
            DispatchQueue.main.async {
                self.busy = false
                switch result {
                case .success(let update): update(self)
                case .failure(let error): self.status = error.localizedDescription
                }
            }
        }
    }
}
