//
//  main.swift
//  UpdateInstaller
//
//  Created by Max Langer on 06.01.26.
//  Copyright © 2026 Max Langer. All rights reserved.
//

import Foundation
import os
import Security

/// Only the fork signed by the helper's actual team may connect to this daemon.
private func appCodeSigningRequirement() -> String? {
    var code: SecCode?
    guard SecCodeCopySelf([], &code) == errSecSuccess, let code else { return nil }
    var staticCode: SecStaticCode?
    guard SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode else { return nil }
    var information: CFDictionary?
    guard SecCodeCopySigningInformation(staticCode, SecCSFlags(rawValue: kSecCSSigningInformation), &information) == errSecSuccess,
          let values = information as? [String: Any],
          let team = values[kSecCodeInfoTeamIdentifier as String] as? String else { return nil }
    return CallerIdentityPolicy.requirement(team: team)
}

class ServiceDelegate: NSObject, NSXPCListenerDelegate {
	/// This method is where the NSXPCListener configures, accepts, and resumes a new incoming NSXPCConnection.
	func listener(_ listener: NSXPCListener, shouldAcceptNewConnection newConnection: NSXPCConnection) -> Bool {
        guard let requirement = appCodeSigningRequirement() else { return false }
		newConnection.setCodeSigningRequirement(requirement)
		newConnection.exportedInterface = NSXPCInterface(with: UpdateInstallerProtocol.self)

		let exportedObject = UpdateInstaller()
		newConnection.exportedObject = exportedObject
		newConnection.resume()
		
		return true
	}
}

// Create the delegate for the service.
let delegate = ServiceDelegate()

// Create and start the listener
let listener = NSXPCListener(machServiceName: "fr.squamifer.Update.UpdateInstaller")
listener.delegate = delegate
listener.resume()

// Keep the main run loop running
RunLoop.current.run()
