// SPDX-License-Identifier: GPL-3.0-or-later
// DeckPad — Dedicated Chinese Steam Sign-In & Owned Library Hub for iPad Pro
import SwiftUI

struct DeckPadSteamView: View {
    let metrics: DeckPadMetrics
    let onOpenDownloads: () -> Void
    var onOpenStore: () -> Void = {}

    @ObservedObject private var store = SteamStore.shared
    @ObservedObject private var signIn = SteamSignInModel.shared

    @State private var account = ""
    @State private var password = ""
    @State private var guardCode = ""
    @State private var confirmSignOut = false
    @State private var passwordSubmitting = false

    private func friendlySteamError(_ raw: String) -> String {
        if raw.contains("error 9") {
            return "Steam 返回错误 9（当前扫码或登录会话已失效/超时）：请确保手机和 iPad 代理畅通后点「刷新二维码」，或直接在右侧用 Steam 登录名与密码登录。"
        }
        if raw.contains("username or password is not right") {
            return "Steam 提示账户名或密码不正确（注意需填写登录账户名，而非个人资料昵称）。"
        }
        if raw.contains("limiting sign-in attempts") {
            return "登录尝试过于频繁，请等待几分钟后再试。"
        }
        if raw.contains("could not be reached") || raw.contains("No internet") {
            return "暂时无法连接 Steam 服务器：\(raw)（建议将小火箭切换为「代理」模式后重试）。"
        }
        return raw
    }

    var body: some View {
        if store.signedIn {
            signedInLibraryView
        } else {
            signInStageView
        }
    }

    // MARK: - Signed-In Steam Library

    private var signedInLibraryView: some View {
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                HStack(spacing: 12) {
                    Image(systemName: "person.crop.circle.fill")
                        .font(.system(size: 28))
                        .foregroundStyle(DeckPadTheme.accentGradient)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.accountName ?? "Steam 账号")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.white)
                        Text("已同步 \(store.owned.count) 款 Steam 资产 · 点击游戏即可查看并下载到 iPad 本地")
                            .font(.system(size: 12))
                            .foregroundStyle(DeckPadTheme.textSecondary)
                    }
                }

                Spacer()

                Button {
                    Task { await store.refresh(interactive: true) }
                } label: {
                    HStack(spacing: 6) {
                        if store.refreshing {
                            ProgressView().controlSize(.small).tint(.white)
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                        Text("刷新游戏库")
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(DeckPadTheme.cardElevated, in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(store.refreshing)

                Button(action: onOpenStore) {
                    HStack(spacing: 6) {
                        Image(systemName: "bag.fill")
                        Text("Steam 商店")
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(DeckPadTheme.indigo)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(DeckPadTheme.indigo.opacity(0.16), in: Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)

                Button(action: onOpenDownloads) {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.down.circle")
                        Text("下载队列")
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(DeckPadTheme.cyan)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(DeckPadTheme.cyan.opacity(0.16), in: Capsule())
                }
                .buttonStyle(.plain)

                Button { confirmSignOut = true } label: {
                    Text("退出登录")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(DeckPadTheme.crimson)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(DeckPadTheme.crimson.opacity(0.14), in: Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, metrics.horizontalPadding)
            .padding(.vertical, 12)
            .background(Color.black.opacity(0.22))

            Divider().overlay(DeckPadTheme.strokeSubtle)

            SteamOwnedList(store: store)
        }
        .alert("退出 Steam 账号？", isPresented: $confirmSignOut) {
            Button("取消", role: .cancel) {}
            Button("退出登录", role: .destructive) { store.signOut() }
        } message: {
            Text("已下载到 iPad 本地的游戏文件和存档会保留，你可以随时重新登录。")
        }
    }

    // MARK: - 13-inch iPad Pro Side-by-Side QR & Password Sign-In

    private var signInStageView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("连接你的 Steam 账号")
                        .font(.system(size: 32, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                    Text("推荐使用手机 Steam App 扫码免密登录。DeckPad 仅将登录令牌保存在 iPad 本地钥匙串中，不保存明文密码。")
                        .font(.system(size: 14))
                        .foregroundStyle(DeckPadTheme.textSecondary)
                }

                if let err = signIn.signInError {
                    HStack(spacing: 10) {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(DeckPadTheme.crimson)
                        Text(friendlySteamError(err))
                            .font(.system(size: 13))
                            .foregroundStyle(.white)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(DeckPadTheme.crimson.opacity(0.16), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }

                let cols = Array(repeating: GridItem(.flexible(), spacing: 22), count: metrics.isTabletWide ? 2 : 1)
                LazyVGrid(columns: cols, spacing: 22) {
                    // Left: QR Sign-in card
                    VStack(spacing: 18) {
                        HStack {
                            Label("扫码登录（推荐）", systemImage: "qrcode")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(.white)
                            Spacer()
                            Button {
                                passwordSubmitting = false
                                signIn.cancelSignIn()
                                signIn.beginQR()
                            } label: {
                                Label("刷新二维码", systemImage: "arrow.clockwise")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(DeckPadTheme.cyan)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(DeckPadTheme.cyan.opacity(0.14), in: Capsule())
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }

                        if let img = signIn.qrImage {
                            Image(uiImage: img)
                                .interpolation(.none)
                                .resizable()
                                .scaledToFit()
                                .frame(width: 240, height: 240)
                                .padding(14)
                                .background(Color.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        } else if signIn.signInBusy && !passwordSubmitting {
                            ProgressView("正在向 Steam 请求登录二维码...")
                                .tint(DeckPadTheme.cyan)
                                .frame(height: 268)
                        } else {
                            VStack(spacing: 12) {
                                Image(systemName: "qrcode")
                                    .font(.system(size: 40))
                                    .foregroundStyle(DeckPadTheme.textMuted)
                                Button {
                                    passwordSubmitting = false
                                    signIn.cancelSignIn()
                                    signIn.beginQR()
                                } label: {
                                    Text("点击生成登录二维码")
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundStyle(.black)
                                        .padding(.horizontal, 18)
                                        .padding(.vertical, 10)
                                        .background(DeckPadTheme.cyan, in: Capsule())
                                        .contentShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                            .frame(height: 268)
                        }

                        Text("打开手机端 Steam App → 底部中间「令牌」→ 扫描上方二维码即可安全登录（如一直转圈，请将手机代理切为「代理」模式）。")
                            .font(.system(size: 13))
                            .foregroundStyle(DeckPadTheme.textSecondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(26)
                    .frame(maxWidth: .infinity, minHeight: 380)
                    .background(DeckPadTheme.cardSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(DeckPadTheme.strokeSubtle, lineWidth: 1).allowsHitTesting(false))

                    // Right: Account + Password + Steam Guard card
                    VStack(alignment: .leading, spacing: 18) {
                        Label("账号密码登录", systemImage: "key.fill")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(.white)

                        if let prompt = signIn.guardPrompt {
                            if let codeType = prompt.codeType {
                                Text(codeType == .device ? "请输入手机 Steam 令牌中的 5 位动态验证码：" : "请输入邮箱收到的 Steam Guard 验证码\(prompt.hint.isEmpty ? "" : "（\(prompt.hint)）")：")
                                    .font(.system(size: 13))
                                    .foregroundStyle(DeckPadTheme.textSecondary)

                                TextField("输入验证码", text: $guardCode)
                                    .textInputAutocapitalization(.characters)
                                    .autocorrectionDisabled()
                                    .padding(14)
                                    .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DeckPadTheme.strokeSubtle, lineWidth: 1).allowsHitTesting(false))

                                Button {
                                    if !guardCode.isEmpty { signIn.submitGuardCode(guardCode) }
                                } label: {
                                    Text("验证并登录")
                                        .font(.system(size: 15, weight: .bold))
                                        .foregroundStyle(.black)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 13)
                                        .background(DeckPadTheme.accentGradient, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                            if prompt.canApprove {
                                Label("也可以直接在手机 Steam App 弹窗里点击「批准」，本页面会自动继续。", systemImage: "checkmark.shield.fill")
                                    .font(.system(size: 13))
                                    .foregroundStyle(DeckPadTheme.emerald)
                            }
                            HStack(spacing: 12) {
                                if signIn.signInBusy {
                                    ProgressView("等待 Steam 确认...").tint(DeckPadTheme.cyan)
                                }
                                Spacer()
                                Button {
                                    passwordSubmitting = false
                                    guardCode = ""
                                    signIn.cancelSignIn()
                                } label: {
                                    Text("返回改用账号密码")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(DeckPadTheme.textSecondary)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 7)
                                        .background(Color.white.opacity(0.08), in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        } else {
                            VStack(alignment: .leading, spacing: 12) {
                                Text("Steam 登录账户名（非昵称）").font(.system(size: 12, weight: .semibold)).foregroundStyle(DeckPadTheme.textSecondary)
                                TextField("请输入 Steam 登录名", text: $account)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                                    .padding(14)
                                    .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DeckPadTheme.strokeSubtle, lineWidth: 1).allowsHitTesting(false))

                                Text("密码").font(.system(size: 12, weight: .semibold)).foregroundStyle(DeckPadTheme.textSecondary)
                                SecureField("请输入密码", text: $password)
                                    .padding(14)
                                    .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(DeckPadTheme.strokeSubtle, lineWidth: 1).allowsHitTesting(false))
                            }

                            let trimmedAccount = account.trimmingCharacters(in: .whitespacesAndNewlines)
                            let canSubmit = !trimmedAccount.isEmpty && !password.isEmpty && !passwordSubmitting

                            Button {
                                guard canSubmit else { return }
                                passwordSubmitting = true
                                signIn.cancelSignIn()
                                signIn.signIn(account: trimmedAccount, password: password)
                            } label: {
                                HStack {
                                    if passwordSubmitting { ProgressView().tint(.black) }
                                    Text(passwordSubmitting ? "正在验证账号密码..." : "登录 Steam")
                                        .font(.system(size: 15, weight: .bold))
                                }
                                .foregroundStyle(.black)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(DeckPadTheme.accentGradient, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .opacity(canSubmit ? 1.0 : 0.45)
                                .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .disabled(!canSubmit)
                        }

                        Spacer(minLength: 0)

                        Text("DeckPad 为开源第三方客户端，与 Valve 无关；所有游戏授权均通过你本人的 Steam 账号在本地校验。")
                            .font(.system(size: 11))
                            .foregroundStyle(DeckPadTheme.textMuted)
                    }
                    .padding(26)
                    .frame(maxWidth: .infinity, minHeight: 380, alignment: .topLeading)
                    .background(DeckPadTheme.cardSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(DeckPadTheme.strokeSubtle, lineWidth: 1).allowsHitTesting(false))
                }
            }
            .padding(.horizontal, metrics.horizontalPadding)
            .padding(.vertical, 28)
            .frame(maxWidth: 1180)
            .frame(maxWidth: .infinity)
        }
        .onAppear {
            passwordSubmitting = false
            if signIn.qrImage == nil && !signIn.signInBusy && signIn.guardPrompt == nil {
                signIn.beginQR()
            }
        }
        .onChange(of: signIn.signInBusy) { _, busy in
            if !busy { passwordSubmitting = false }
        }
        .onChange(of: signIn.guardPrompt) { _, prompt in
            if prompt != nil { passwordSubmitting = false }
        }
        .onChange(of: signIn.signInError) { _, err in
            if err != nil { passwordSubmitting = false }
        }
        .onDisappear {
            passwordSubmitting = false
            signIn.cancelSignIn()
        }
    }
}
