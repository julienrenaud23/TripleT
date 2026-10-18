//
//  SchoolAssistant.swift
//  SchoolAssistant
//
//  Created by Miah Leroux on 2026-10-17.
//

import AppIntents

struct SchoolAssistant: AppIntent {
    static var title: LocalizedStringResource { "SchoolAssistant" }
    
    func perform() async throws -> some IntentResult {
        return .result()
    }
}
