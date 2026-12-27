import UIKit

extension Field {
    init(_ t: UITextInputTraits) {
        self.init()
        corrects = t.autocorrectionType != .no
        switch t.autocapitalizationType ?? .sentences {
        case .none: capitals = .none
        case .words: capitals = .words
        case .allCharacters: capitals = .all
        default: capitals = .sentences
        }
        let kinds: [UITextContentType] = [.emailAddress, .URL, .username, .password, .newPassword, .oneTimeCode, .telephoneNumber, .creditCardNumber]
        let content = (t.textContentType ?? nil).map { kinds.contains($0) } ?? false
        exact = content || t.isSecureTextEntry == true || [.emailAddress, .URL, .numberPad, .phonePad, .decimalPad, .asciiCapableNumberPad].contains(t.keyboardType ?? .default)
        if exact { capitals = .none }
    }
}

extension Board {
    static func enterName(_ t: UIReturnKeyType) -> (String, Bool) {
        switch t {
        case .go: return ("go", true)
        case .google, .yahoo, .search: return ("search", true)
        case .join: return ("join", true)
        case .next: return ("next", true)
        case .route: return ("route", true)
        case .send: return ("send", true)
        case .done: return ("done", true)
        case .continue: return ("continue", true)
        case .emergencyCall: return ("call", true)
        default: return ("return", false)
        }
    }
}
