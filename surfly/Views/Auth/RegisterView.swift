import SwiftUI

struct RegisterView: View {
    @EnvironmentObject var authVM: AuthViewModel
    @Environment(\.dismiss) private var dismiss
    
    @State private var name = ""
    @State private var email = ""
    @State private var password = ""
    @State private var confirmPassword = ""
    @State private var accountType: AccountType = .surfer
    @State private var surfStance: SurfStance?
    
    var onRegisterSuccess: (() -> Void)? = nil
    
    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                HStack(spacing: 14) {
                    SurflyBrandMark(size: 58)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("CREATE ACCOUNT")
                            .font(.caption.weight(.bold))
                            .foregroundColor(SurflyTheme.primaryTeal)

                        Text("Começa a tua jornada no surf")
                            .font(.system(size: 26, weight: .bold))
                            .foregroundColor(SurflyTheme.darkSlate)
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 12)
                
                VStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("COMO VAIS USAR O SURFLY?").font(.caption.weight(.semibold)).foregroundStyle(SurflyTheme.mutedText)
                        ForEach(AccountType.allCases) { type in
                            Button { accountType = type } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: type.symbol).font(.title2).frame(width: 34)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(type.title).font(.headline)
                                        Text(type.detail).font(.caption)
                                    }
                                    Spacer()
                                    Image(systemName: accountType == type ? "checkmark.circle.fill" : "circle")
                                }.padding(16).foregroundStyle(SurflyTheme.darkSlate)
                                    .background(accountType == type ? SurflyTheme.softMint : .white, in: RoundedRectangle(cornerRadius: 16))
                                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(accountType == type ? SurflyTheme.forecastTeal : SurflyTheme.cardBorder))
                            }.buttonStyle(.plain).accessibilityAddTraits(accountType == type ? .isSelected : [])
                        }
                    }
                    if accountType == .surfer {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("STANCE").font(.caption.weight(.semibold)).foregroundStyle(SurflyTheme.mutedText)
                            ForEach(SurfStance.allCases) { stance in
                                Button { surfStance = stance } label: {
                                    HStack(spacing: 12) {
                                        Image(systemName: stance.symbol).font(.title2).frame(width: 34)
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(stance.title).font(.headline)
                                            Text(stance.detail).font(.caption)
                                        }
                                        Spacer()
                                        Image(systemName: surfStance == stance ? "checkmark.circle.fill" : "circle")
                                    }.padding(16).foregroundStyle(SurflyTheme.darkSlate)
                                        .background(surfStance == stance ? SurflyTheme.softMint : .white, in: RoundedRectangle(cornerRadius: 16))
                                        .overlay(RoundedRectangle(cornerRadius: 16).stroke(surfStance == stance ? SurflyTheme.forecastTeal : SurflyTheme.cardBorder))
                                }.buttonStyle(.plain).accessibilityAddTraits(surfStance == stance ? .isSelected : [])
                            }
                        }
                    }
                    inputField(title: "NOME", icon: "person", placeholder: "Wilton Junior", text: $name)
                    inputField(title: "EMAIL", icon: "envelope", placeholder: "teu.email@exemplo.com", text: $email, isEmail: true)
                    secureInputField(title: "PALAVRA-PASSE", placeholder: "Mínimo 6 caracteres", text: $password)
                    secureInputField(title: "CONFIRMAR PALAVRA-PASSE", placeholder: "Repete a palavra-passe", text: $confirmPassword)
                    
                    if let error = authVM.errorMessage {
                        Text(error)
                            .font(.caption)
                            .foregroundColor(SurflyTheme.accentCoralText)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(SurflyTheme.alertCoral)
                            .cornerRadius(10)
                    }
                }
                
                Button {
                    Task {
                        if await authVM.register(name: name, email: email, password: password, confirmPassword: confirmPassword,
                                                 type: accountType, stance: accountType == .surfer ? surfStance : nil) {
                            onRegisterSuccess?()
                        }
                    }
                } label: {
                    HStack {
                        if authVM.isLoading {
                            ProgressView().tint(.white)
                        } else {
                            Text("Criar Conta e Entrar")
                                .font(.headline)
                        }
                    }
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(SurflyTheme.primaryTeal)
                    .cornerRadius(16)
                }
                .disabled(authVM.isLoading || (accountType == .surfer && surfStance == nil))
            }
            .padding(24)
        }
        .background(SurflyTheme.background.ignoresSafeArea())
    }
    
    private func inputField(title: String, icon: String, placeholder: String, text: Binding<String>, isEmail: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundColor(.secondary)
            HStack {
                Image(systemName: icon).foregroundColor(.secondary)
                TextField(placeholder, text: text)
                    .textInputAutocapitalization(isEmail ? .never : .words)
                    .keyboardType(isEmail ? .emailAddress : .default)
                    .autocorrectionDisabled()
            }
            .padding()
            .background(Color.white)
            .cornerRadius(14)
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.gray.opacity(0.2), lineWidth: 1))
        }
    }
    
    private func secureInputField(title: String, placeholder: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundColor(.secondary)
            HStack {
                Image(systemName: "lock").foregroundColor(.secondary)
                SecureField(placeholder, text: text)
            }
            .padding()
            .background(Color.white)
            .cornerRadius(14)
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.gray.opacity(0.2), lineWidth: 1))
        }
    }
}
