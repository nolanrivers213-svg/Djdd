import SwiftUI
import LocalAuthentication

enum ItemSize: String, Codable, CaseIterable {
    case small = "Small", medium = "Medium", large = "Large"
}

struct Request: Identifiable, Codable {
    var id = UUID()
    var name = "", address = "", phone = "", email = "", notes = ""
    var fidget: ItemSize?
    var dragon: ItemSize?
    var completed = false
    var created = Date()

    var isValid: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && (fidget != nil || dragon != nil)
    }
    var items: String {
        [fidget.map { "\($0.rawValue) Christmas fidget" }, dragon.map { "\($0.rawValue) dragon" }]
            .compactMap { $0 }.joined(separator: ", ")
    }
}

final class Store: ObservableObject {
    @Published var requests: [Request] = [] { didSet { save() } }
    @Published var draft = Request()

    private let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    private var data: URL { folder.appendingPathComponent("requests.json") }
    var doc: URL { folder.appendingPathComponent("Requests.txt") }

    init() {
        guard let saved = try? Data(contentsOf: data) else { return }
        if let list = try? JSONDecoder().decode([Request].self, from: saved) {
            requests = list
        } else {
            try? saved.write(to: folder.appendingPathComponent("requests-backup.json"))
        }
    }

    private func save() {
        try? JSONEncoder().encode(requests).write(to: data, options: [.atomic, .completeFileProtection])
        let text = requests.map { r in
            """
            \(r.name) (\(r.completed ? "Completed" : "Open"))
            Items: \(r.items)
            Address: \(r.address)
            Phone: \(r.phone)
            Email: \(r.email)
            Notes: \(r.notes)
            Added: \(r.created.formatted())
            """
        }.joined(separator: "\n\n")
        try? text.write(to: doc, atomically: true, encoding: .utf8)
    }
}

@main
struct RequestTrackerApp: App {
    @StateObject private var store = Store()
    @State private var unlocked = false
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            Group {
                if unlocked { NewRequestView() } else { LockView(unlocked: $unlocked) }
            }
            .environmentObject(store)
            .tint(Color(red: 0.72, green: 0.11, blue: 0.17))
            .onChange(of: phase) { _, new in if new == .background { unlocked = false } }
        }
    }
}

struct LockView: View {
    @Binding var unlocked: Bool
    @State private var code = ""
    @State private var wrong = false
    private let keys = ["1","2","3","4","5","6","7","8","9","face","0","del"]

    var body: some View {
        VStack(spacing: 28) {
            Image(systemName: "gift.fill").font(.system(size: 52)).foregroundStyle(.tint)
            Text(wrong ? "Wrong code, try again" : "Enter your code").font(.title3.weight(.semibold))
            HStack(spacing: 18) {
                ForEach(0..<4, id: \.self) { i in
                    Circle().fill(i < code.count ? Color.primary : Color.secondary.opacity(0.25))
                        .frame(width: 14, height: 14)
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(78), spacing: 20), count: 3), spacing: 16) {
                ForEach(keys, id: \.self) { key in
                    Button { tap(key) } label: {
                        Group {
                            if key == "face" { Image(systemName: "faceid") }
                            else if key == "del" { Image(systemName: "delete.left") }
                            else { Text(key) }
                        }
                        .font(.title)
                        .frame(width: 78, height: 78)
                        .background(Color.secondary.opacity(0.12), in: Circle())
                    }
                    .foregroundStyle(.primary)
                }
            }
        }
        .task { faceID() }
    }

    private func tap(_ key: String) {
        if key == "face" { faceID(); return }
        if key == "del" { _ = code.popLast(); return }
        wrong = false
        code += key
        if code.count == 4 {
            if code == "1205" { unlocked = true } else { wrong = true; code = "" }
        }
    }

    private func faceID() {
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) else { return }
        context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics,
                               localizedReason: "Unlock your requests") { ok, _ in
            if ok { DispatchQueue.main.async { unlocked = true } }
        }
    }
}

struct RequestFields: View {
    @Binding var request: Request

    var body: some View {
        Section("Person") {
            TextField("Name", text: $request.name).textContentType(.name)
            TextField("Address", text: $request.address, axis: .vertical)
            TextField("Phone", text: $request.phone).keyboardType(.phonePad)
            TextField("Email", text: $request.email)
                .keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
        }
        sizePicker("ð Christmas fidget", $request.fidget)
        sizePicker("ð Dragon", $request.dragon)
        Section("Notes") {
            TextField("Colors, deadline, anything else", text: $request.notes, axis: .vertical)
                .lineLimit(3...8)
        }
    }

    private func sizePicker(_ title: String, _ selection: Binding<ItemSize?>) -> some View {
        Section(title) {
            Picker(title, selection: selection) {
                Text("None").tag(ItemSize?.none)
                ForEach(ItemSize.allCases, id: \.self) { Text($0.rawValue).tag(Optional($0)) }
            }
            .pickerStyle(.segmented)
        }
    }
}

struct NewRequestView: View {
    @EnvironmentObject var store: Store
    @State private var showAdmin = false
    @State private var showSaved = false

    var body: some View {
        NavigationStack {
            Form {
                RequestFields(request: $store.draft)
                Button("Save request") {
                    store.draft.created = Date()
                    store.requests.insert(store.draft, at: 0)
                    store.draft = Request()
                    showSaved = true
                }
                .frame(maxWidth: .infinity)
                .font(.headline)
                .disabled(!store.draft.isValid)
            }
            .navigationTitle("New request")
            .toolbar { Button("Admin") { showAdmin = true } }
            .sheet(isPresented: $showAdmin) { AdminView() }
            .alert("Request saved", isPresented: $showSaved) { Button("OK") {} }
        }
    }
}

struct AdminView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var showCompleted = false
    @State private var search = ""

    private var shown: [Request] {
        store.requests.filter {
            $0.completed == showCompleted && (search.isEmpty || $0.name.localizedCaseInsensitiveContains(search))
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Picker("Status", selection: $showCompleted) {
                    Text("Open").tag(false)
                    Text("Completed").tag(true)
                }
                .pickerStyle(.segmented)

                ForEach(shown) { r in
                    NavigationLink {
                        EditView(request: r)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(r.name).font(.headline)
                            Text(r.items).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    .swipeActions(edge: .leading) {
                        Button(r.completed ? "Reopen" : "Complete") {
                            if let i = store.requests.firstIndex(where: { $0.id == r.id }) {
                                store.requests[i].completed.toggle()
                            }
                        }
                        .tint(.green)
                    }
                    .swipeActions {
                        Button("Delete", role: .destructive) {
                            store.requests.removeAll { $0.id == r.id }
                        }
                    }
                }
                if shown.isEmpty {
                    Text("No requests here yet.").foregroundStyle(.secondary)
                }
            }
            .searchable(text: $search, prompt: "Search names")
            .navigationTitle("Admin")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                if !store.requests.isEmpty {
                    ToolbarItem(placement: .primaryAction) { ShareLink("Export doc", item: store.doc) }
                }
            }
        }
    }
}

struct EditView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State var request: Request

    var body: some View {
        Form {
            RequestFields(request: $request)
            Toggle("Completed", isOn: $request.completed)
        }
        .navigationTitle("Edit request")
        .toolbar {
            Button("Save") {
                if let i = store.requests.firstIndex(where: { $0.id == request.id }) {
                    store.requests[i] = request
                }
                dismiss()
            }
            .disabled(!request.isValid)
        }
    }
}
