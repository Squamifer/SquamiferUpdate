//
//  HomebrewCheckerOperation.swift
//  Latest
//
//  Created by Max Langer on 12.03.22.
//  Copyright © 2022 Max Langer. All rights reserved.
//

import Cocoa

// Modified for Squamifer Update, 2026. Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.

/// The operation for checking for updates via Homebrew.
class HomebrewCheckerOperation: StatefulOperation, UpdateCheckerOperation, @unchecked Sendable {
	
	static var sourceType: App.Source {
		return .none
	}
	
	/// The bundle to be checked for updates.
	private let bundle: App.Bundle
	
	/// The update fetched during the checking operation.
	fileprivate var update: App.Update?
	
	private let repository: UpdateRepository?
	
	static func canPerformUpdateCheck(forAppAt url: URL) -> Bool {
		return true
	}
		
	required init(with bundle: App.Bundle, repository: UpdateRepository?, completionBlock: @escaping UpdateCheckerCompletionBlock) {
		self.bundle =  bundle
		self.repository = repository
		
		super.init()
		
		self.completionBlock = { [weak self] in
            guard let self, !self.isCancelled else { return }
			if let update = self.update {
				completionBlock(.success(update))
			} else {
				completionBlock(.failure(self.error ?? UpdateError.updateInfoUnavailable))
			}
		}
	}
	
	
	// MARK: - Operation

	override func execute() {
		Task {
            if let plan = try? await HomebrewProvider.shared.plan(for: bundle) {
                guard !isCancelled else { finish(); return }
                update = App.Update(app: bundle,
                    remoteVersion: plan.cask.outdated ? VersionParser.parse(combinedVersionNumber: plan.cask.version) : bundle.version,
                    minimumOSVersion: nil, source: .homebrew, date: nil, releaseNotes: nil,
                    updateAction: .builtIn(block: { _ in UpdateQueue.shared.addOperation(HomebrewUpdateOperation(plan: plan)) }))
                finish()
            } else { checkCatalogue() }
        }
    }

    private func checkCatalogue() {
		guard let repository else {
			self.finish()
			return
		}
		
        repository.updateInfo(for: bundle) { result in
            guard !self.isCancelled else { self.finish(); return }
            switch result {
            case .success(let entry):
                if let entry {
                    self.update = App.Update(app: self.bundle, remoteVersion: entry.version, minimumOSVersion: entry.minimumOSVersion, source: .homebrew, date: nil, releaseNotes: nil, updateAction: .checkOnly)
                }
                self.finish()
            case .failure(let error): self.finish(with: error)
            }
        }
	}
	
}
