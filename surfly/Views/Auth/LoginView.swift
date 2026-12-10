import SwiftUI

struct LoginView: View {
    @EnvironmentObject var authVM: AuthViewModel
    @Environment(\.dismiss) private var dismiss
    
    @State private var email = ""
    @State private var password = ""
    @State private var showRegister = false
    @State private var flowID = UUID()
    
    var onLoginSuccess: (() -> Void)? = nil
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 28) {
                    // Cabeçalho com Identidade Visual Surfly
                    VStack(spacing: 12) {
                        ZStack {
                            Circle()
                                .fill(SurflyTheme.softMint)
                                .frame(width: 84, height: 84)
                            
                            SurflyBrandMark(size: 66)
                        }
                        
                        Text("Welcome to Surfly")
                            .font(.system(size: 28, weight: .bold))
                            .foregroundColor(SurflyTheme.darkSlate)
                        
                        Text("Sign in for AI feedback on your stance, lesson planning and progress tracking.")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 16)
                    }
                    .padding(.top, 24)
                    
                    // Formulário
                    VStack(spacing: 16) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("EMAIL")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(.secondary)
                            
                            HStack {
                                Image(systemName: "envelope")
                                    .foregroundColor(.secondary)
                                TextField("you@example.com", text: $email)
                                    .textInputAutocapitalization(.never)
                                    .keyboardType(.emailAddress)
                                    .autocorrectionDisabled()
                            }
                            .padding()
                            .background(Color.white)
                            .cornerRadius(14)
                            .overlay(
                                RoundedRectangle(cornerRadius: 14)
                                    .stroke(Color.gray.opacity(0.2), lineWidth: 1)
                            )
                        }
                        
                        VStack(alignment: .leading, spacing: 8) {
                            Text("PASSWORD")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(.secondary)
                            
                            HStack {
                                Image(systemName: "lock")
                                    .foregroundColor(.secondary)
                                SecureField("••••••••", text: $password)
                            }
                            .padding()
                            .background(Color.white)
                            .cornerRadius(14)
                            .overlay(
                                RoundedRectangle(cornerRadius: 14)
                                    .stroke(Color.gray.opacity(0.2), lineWidth: 1)
                            )
                        }
                        
                        if let error = authVM.errorMessage {
                            HStack {
                                Image(systemName: "exclamationmark.triangle.fill")
                                Text(error)
                            }
                            .font(.caption)
                            .foregroundColor(SurflyTheme.accentCoralText)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(SurflyTheme.alertCoral)
                            .cornerRadius(10)
                        }
                    }
                    
                    // Botão Principal de Login
                    Button {
                        Task {
                            let requestFlow = flowID
                            await authVM.signIn(email: email, password: password)
                            if authVM.isAuthenticated, authVM.authenticationFlowID == requestFlow {
                                onLoginSuccess?()
                                dismiss()
                            }
                        }
                    } label: {
                        HStack {
                            if authVM.isLoading {
                                ProgressView()
                                    .tint(.white)
                            } else {
                                Text("Sign in")
                                    .font(.headline)
                                Image(systemName: "arrow.right")
                            }
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(SurflyTheme.primaryTeal)
                        .cornerRadius(16)
                    }
                    .disabled(authVM.isLoading)
                    
                    // Link para Registo
                    HStack(spacing: 4) {
                        Text("New to Surfly?")
                            .foregroundColor(.secondary)
                        Button("Create an account") {
                            showRegister = true
                        }
                        .fontWeight(.bold)
                        .foregroundColor(SurflyTheme.primaryTeal)
                    }
                    .font(.subheadline)
                }
                .padding(24)
            }
            .background(SurflyTheme.background.ignoresSafeArea())
            .onAppear { flowID = authVM.beginAuthenticationFlow() }
            .onDisappear { authVM.endAuthenticationFlow(flowID) }
            .navigationDestination(isPresented: $showRegister) {
                RegisterView(onRegisterSuccess: {
                    onLoginSuccess?()
                    dismiss()
                })
            }
        }
    }
}
