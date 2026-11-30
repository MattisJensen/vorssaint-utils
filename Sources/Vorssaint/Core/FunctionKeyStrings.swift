// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

struct FunctionKeyStrings {
    let title: String
    let enable: String
    let apps: String
    let description: String
    let standard: String
    let media: String
    let failure: String

    static func localized(_ language: AppLanguage) -> Self {
        switch language {
        case .enUS:
            return Self(title: "Function Keys", enable: "Change function keys by app", apps: "Apps",
                        description: "Choose how F1–F12 work in each app. Unlisted apps follow macOS.",
                        standard: "Standard F-keys", media: "Media keys",
                        failure: "Couldn’t change the keyboard’s function key mode.")
        case .ptBR:
            return Self(title: "Teclas de função", enable: "Alterar teclas de função por app", apps: "Apps",
                        description: "Escolha como F1–F12 funcionam em cada app. Os demais seguem o macOS.",
                        standard: "Teclas F padrão", media: "Teclas de mídia",
                        failure: "Não foi possível alterar o modo das teclas de função.")
        case .tr:
            return Self(title: "İşlev Tuşları", enable: "İşlev tuşlarını uygulamaya göre değiştir", apps: "Uygulamalar",
                        description: "F1–F12 tuşlarının her uygulamada nasıl çalışacağını seçin. Diğer uygulamalar macOS ayarını kullanır.",
                        standard: "Standart F tuşları", media: "Medya tuşları",
                        failure: "Klavyenin işlev tuşu modu değiştirilemedi.")
        case .ru:
            return Self(title: "Функциональные клавиши", enable: "Менять режим клавиш для каждого приложения", apps: "Приложения",
                        description: "Выберите действие клавиш F1–F12 для каждого приложения. Остальные используют настройки macOS.",
                        standard: "Стандартные клавиши F", media: "Мультимедийные клавиши",
                        failure: "Не удалось изменить режим функциональных клавиш.")
        case .es:
            return Self(title: "Teclas de función", enable: "Cambiar las teclas de función por app", apps: "Apps",
                        description: "Elige cómo funcionan F1–F12 en cada app. Las demás usan el ajuste de macOS.",
                        standard: "Teclas F estándar", media: "Teclas multimedia",
                        failure: "No se pudo cambiar el modo de las teclas de función.")
        case .sk:
            return Self(title: "Funkčné klávesy", enable: "Meniť režim klávesov podľa aplikácie", apps: "Aplikácie",
                        description: "Vyberte správanie klávesov F1–F12 v každej aplikácii. Ostatné používajú nastavenie macOS.",
                        standard: "Štandardné klávesy F", media: "Mediálne klávesy",
                        failure: "Režim funkčných klávesov sa nepodarilo zmeniť.")
        case .de:
            return Self(title: "Funktionstasten", enable: "Funktionstasten je App umschalten", apps: "Apps",
                        description: "Lege fest, wie F1–F12 in jeder App funktionieren. Für andere Apps gilt die macOS-Einstellung.",
                        standard: "Standard-F-Tasten", media: "Medientasten",
                        failure: "Der Modus der Funktionstasten konnte nicht geändert werden.")
        case .fr:
            return Self(title: "Touches de fonction", enable: "Adapter les touches de fonction à chaque app", apps: "Apps",
                        description: "Choisissez le rôle des touches F1–F12 dans chaque app. Les autres suivent le réglage de macOS.",
                        standard: "Touches F standard", media: "Touches multimédias",
                        failure: "Impossible de modifier le mode des touches de fonction du clavier.")
        case .it:
            return Self(title: "Tasti funzione", enable: "Cambia i tasti funzione per app", apps: "App",
                        description: "Scegli come funzionano F1–F12 in ogni app. Le altre usano l’impostazione di macOS.",
                        standard: "Tasti F standard", media: "Tasti multimediali",
                        failure: "Impossibile cambiare la modalità dei tasti funzione.")
        case .ja:
            return Self(title: "ファンクションキー", enable: "アプリごとにファンクションキーを切り替える", apps: "アプリ",
                        description: "アプリごとに F1〜F12 の動作を選択します。一覧にないアプリでは macOS の設定が使われます。",
                        standard: "標準の F キー", media: "メディアキー",
                        failure: "ファンクションキーのモードを変更できませんでした。")
        case .ko:
            return Self(title: "기능 키", enable: "앱별로 기능 키 전환", apps: "앱",
                        description: "앱마다 F1~F12의 동작을 선택합니다. 목록에 없는 앱은 macOS 설정을 따릅니다.",
                        standard: "표준 F 키", media: "미디어 키",
                        failure: "키보드의 기능 키 모드를 변경하지 못했습니다.")
        case .uk:
            return Self(title: "Функціональні клавіші", enable: "Змінювати режим клавіш залежно від програми", apps: "Програми",
                        description: "Виберіть, як працюють F1–F12 у кожній програмі. Решта використовують параметр macOS.",
                        standard: "Стандартні клавіші F", media: "Мультимедійні клавіші",
                        failure: "Не вдалося змінити режим функціональних клавіш.")
        case .zhHans:
            return Self(title: "功能键", enable: "按应用切换功能键", apps: "应用",
                        description: "为每个应用选择 F1–F12 的行为。未列出的应用使用 macOS 设置。",
                        standard: "标准 F 键", media: "媒体键",
                        failure: "无法更改键盘的功能键模式。")
        case .zhTW:
            return Self(title: "功能鍵", enable: "依 App 切換功能鍵", apps: "App",
                        description: "選擇各 App 的 F1–F12 按鍵行為。未列出的 App 會使用 macOS 設定。",
                        standard: "標準 F 鍵", media: "媒體鍵",
                        failure: "無法更改鍵盤的功能鍵模式。")
        case .zhHK:
            return Self(title: "功能鍵", enable: "按 App 切換功能鍵", apps: "App",
                        description: "選擇每個 App 的 F1–F12 按鍵行為。未列出的 App 會使用 macOS 設定。",
                        standard: "標準 F 鍵", media: "媒體鍵",
                        failure: "未能更改鍵盤的功能鍵模式。")
        }
    }
}
