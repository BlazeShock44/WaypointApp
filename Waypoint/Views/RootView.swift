import SwiftUI

struct RootView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        TabView {
            NavigationStack {
                MapSpoofView()
            }
            .tabItem { Label("Map", systemImage: "map") }

            NavigationStack {
                JourneyView()
            }
            .tabItem { Label("Journey", systemImage: "car.fill") }
        }
        .sheet(isPresented: $model.isCellularStartPresented) {
            CellularStartView()
                .environmentObject(model)
        }
        .sheet(isPresented: $model.isSetupPresented) {
            NavigationStack {
                SetupView()
            }
        }
        .alert(item: $model.alert) { alert in
            Alert(
                title: Text(alert.title),
                message: Text(alert.message),
                dismissButton: .default(Text("OK"))
            )
        }
    }
}

