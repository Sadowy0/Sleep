import Foundation

/// Lightweight compile-time-free localisation helper.
/// Supports the most popular languages globally.
enum L10n {
    
    // MARK: - Language detection
    
    private enum Lang: String {
        case en, pl, es, fr, de, it, pt, ru, zh, ja, ko, ar, hi
        
        static var current: Lang {
            guard let pref = Locale.preferredLanguages.first else { return .en }
            let prefix = String(pref.prefix(2))
            return Lang(rawValue: prefix) ?? .en
        }
    }
    
    private static func string(
        en: String, pl: String, es: String, fr: String, de: String,
        it: String, pt: String, ru: String, zh: String, ja: String,
        ko: String, ar: String, hi: String
    ) -> String {
        switch Lang.current {
        case .en: return en
        case .pl: return pl
        case .es: return es
        case .fr: return fr
        case .de: return de
        case .it: return it
        case .pt: return pt
        case .ru: return ru
        case .zh: return zh
        case .ja: return ja
        case .ko: return ko
        case .ar: return ar
        case .hi: return hi
        }
    }
    
    // MARK: - Menu items
    
    static var turnOffSleep: String {
        string(en: "Turn off sleep", pl: "Wyłącz usypianie", es: "Desactivar reposo", fr: "Désactiver la veille",
               de: "Ruhezustand deaktivieren", it: "Disattiva lo stop", pt: "Desativar o repouso", ru: "Выключить режим сна",
               zh: "关闭睡眠", ja: "スリープをオフにする", ko: "수면 모드 끄기", ar: "إيقاف السكون", hi: "स्लीप बंद करें")
    }
    
    static var turnOnSleep: String {
        string(en: "Turn on sleep", pl: "Włącz usypianie", es: "Activar reposo", fr: "Activer la veille",
               de: "Ruhezustand aktivieren", it: "Attiva lo stop", pt: "Ativar o repouso", ru: "Включить режим сна",
               zh: "开启睡眠", ja: "スリープをオンにする", ko: "수면 모드 켜기", ar: "تشغيل السكون", hi: "स्लीप चालू करें")
    }
    
    static var quitSleep: String {
        string(en: "Quit Sleep", pl: "Zakończ Sleep", es: "Salir de Sleep", fr: "Quitter Sleep",
               de: "Sleep beenden", it: "Esci da Sleep", pt: "Encerrar Sleep", ru: "Завершить Sleep",
               zh: "退出 Sleep", ja: "Sleepを終了", ko: "Sleep 종료", ar: "إنهاء Sleep", hi: "Sleep से बाहर निकलें")
    }
    
    // MARK: - Tooltips
    
    static var tooltipAllowed: String {
        string(en: "Sleep is on", pl: "Usypianie włączone", es: "Reposo activado", fr: "Veille activée",
               de: "Ruhezustand ist an", it: "Stop attivo", pt: "Repouso ativado", ru: "Режим сна включен",
               zh: "睡眠已开启", ja: "スリープはオンです", ko: "수면 모드 켜짐", ar: "السكون قيد التشغيل", hi: "स्लीप चालू है")
    }
    
    static var tooltipBlocked: String {
        string(en: "Sleep is off", pl: "Usypianie wyłączone", es: "Reposo desactivado", fr: "Veille désactivée",
               de: "Ruhezustand ist aus", it: "Stop disattivo", pt: "Repouso desativado", ru: "Режим сна выключен",
               zh: "睡眠已关闭", ja: "スリープはオフです", ko: "수면 모드 꺼짐", ar: "السكون متوقف", hi: "स्लीप बंद है")
    }
    
    // MARK: - Alerts
    
    static var cannotChange: String {
        string(en: "Cannot change sleep mode.", pl: "Nie można zmienić trybu uśpienia.",
               es: "No se puede cambiar el modo de reposo.", fr: "Impossible de modifier le mode veille.",
               de: "Ruhezustand kann nicht geändert werden.", it: "Impossibile modificare la modalità stop.",
               pt: "Não é possível alterar o modo de repouso.", ru: "Невозможно изменить режим сна.",
               zh: "无法更改睡眠模式。", ja: "スリープモードを変更できません。", ko: "수면 모드를 변경할 수 없습니다.",
               ar: "لا يمكن تغيير وضع السكون.", hi: "स्लीप मोड नहीं बदला जा सकता।")
    }
    
    static var checkAdmin: String {
        string(en: "Check administrator privileges.", pl: "Sprawdź uprawnienia administratora.",
               es: "Compruebe los privilegios de administrador.", fr: "Vérifiez les privilèges d'administrateur.",
               de: "Administratorrechte überprüfen.", it: "Verifica i privilegi di amministratore.",
               pt: "Verifique os privilégios de administrador.", ru: "Проверьте права администратора.",
               zh: "请检查管理员权限。", ja: "管理者権限を確認してください。", ko: "관리자 권한을 확인하십시오.",
               ar: "تحقق من امتيازات المسؤول.", hi: "व्यवस्थापक विशेषाधिकार जांचें।")
    }
    
    static var cannotSetupPerms: String {
        string(en: "Cannot set up permissions.", pl: "Nie można skonfigurować uprawnień.",
               es: "No se pueden configurar los permisos.", fr: "Impossible de configurer les autorisations.",
               de: "Berechtigungen können nicht eingerichtet werden.", it: "Impossibile configurare le autorizzazioni.",
               pt: "Não foi possível configurar as permissões.", ru: "Не удалось настроить разрешения.",
               zh: "无法设置权限。", ja: "アクセス権を設定できません。", ko: "권한을 설정할 수 없습니다.",
               ar: "لا يمكن إعداد الأذونات.", hi: "अनुमतियाँ सेट नहीं की जा सकतीं।")
    }
    
    static var unsupportedUsername: String {
        string(en: "Unsupported user name.", pl: "Nieobsługiwana nazwa użytkownika.",
               es: "Nombre de usuario no soportado.", fr: "Nom d'utilisateur non pris en charge.",
               de: "Nicht unterstützter Benutzername.", it: "Nome utente non supportato.",
               pt: "Nome de usuário não suportado.", ru: "Неподдерживаемое имя пользователя.",
               zh: "不支持的用户名。", ja: "サポートされていないユーザー名です。", ko: "지원되지 않는 사용자 이름입니다.",
               ar: "اسم المستخدم غير مدعوم.", hi: "असमर्थित उपयोगकर्ता नाम।")
    }
    
    // MARK: - Launch notification
    
    static var launchInfo: String {
        string(en: "Sleep remains available from the menu bar.", pl: "Sleep jest dostępny z paska menu.",
               es: "Sleep sigue disponible en la barra de menú.", fr: "Sleep reste disponible dans la barre des menus.",
               de: "Sleep bleibt in der Menüleiste verfügbar.", it: "Sleep rimane disponibile nella barra dei menu.",
               pt: "O Sleep continua disponível na barra de menus.", ru: "Sleep остается доступным в строке меню.",
               zh: "Sleep 仍在菜单栏中可用。", ja: "Sleepは引き続きメニューバーから利用できます。",
               ko: "메뉴 막대에서 Sleep을 계속 사용할 수 있습니다.", ar: "لا يزال Sleep متاحًا من شريط القوائم.",
               hi: "Sleep मेनू बार से उपलब्ध रहता है।")
    }
}
