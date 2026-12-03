import SwiftUI

struct ServerAccountLoginSheet: View {
    @EnvironmentObject var hub: PersonalHubStore
    @Environment(\.dismiss) private var dismiss

    @State private var urlInput: String = ""
    @State private var usernameInput: String = "admin"
    @State private var passwordInput: String = ""

    var body: some View {
        NavigationStack {
            Form {
                Section(
                    header: Text("Địa chỉ Tên miền Cloudflare / Server"),
                    footer: Text("Ví dụ: https://healthy.tenmiencuaban.com (hoặc IP nội bộ http://192.168.110.251:3456)")
                ) {
                    TextField("https://healthy.tenmien.com", text: $urlInput)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)
                        .font(.system(.subheadline, design: .monospaced))
                }

                Section(header: Text("Tài khoản quản trị")) {
                    TextField("Tài khoản (Username)", text: $usernameInput)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)

                    SecureField("Mật khẩu (Password)", text: $passwordInput)
                }

                if let err = hub.authErrorMessage {
                    Section {
                        Text(err)
                            .font(.caption)
                            .foregroundColor(.red)
                    }
                }

                Section {
                    Button {
                        hub.serverBaseURL = urlInput
                        hub.serverUsername = usernameInput
                        hub.loginToServer(password: passwordInput) { ok in
                            if ok {
                                dismiss()
                            }
                        }
                    } label: {
                        HStack {
                            Spacer()
                            if hub.isSyncing {
                                ProgressView()
                                    .padding(.trailing, 8)
                            }
                            Text("Đăng nhập & Đồng bộ ngay")
                                .fontWeight(.bold)
                            Spacer()
                        }
                    }
                    .disabled(urlInput.trimmingCharacters(in: .whitespaces).isEmpty || passwordInput.isEmpty || hub.isSyncing)

                    if hub.isAuthenticated {
                        Button(role: .destructive) {
                            hub.logoutServer()
                            dismiss()
                        } label: {
                            HStack {
                                Spacer()
                                Text("Đăng xuất phiên hiện tại")
                                Spacer()
                            }
                        }
                    }
                }
            }
            .navigationTitle("Đăng Nhập Server")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                urlInput = hub.serverBaseURL
                usernameInput = hub.serverUsername
                hub.authErrorMessage = nil
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
    }
}
