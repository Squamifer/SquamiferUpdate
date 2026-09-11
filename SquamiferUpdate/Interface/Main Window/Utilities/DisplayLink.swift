//
//  DisplayLink.swift
//
//  Created by Max Langer on 23.05.17.
//  Copyright © 2017 Max Langer. All rights reserved.
//

// Modified for Squamifer Update, 2026-09-11. Copyright © 2026 Squamifer — squamifer.fr. GNU GPL v3.

import AppKit
import QuartzCore

/// Main-run-loop animation clock. No display handles, force unwraps or background AppKit access.
final class DisplayLink: NSObject {
    private(set) var duration: Double?
    var completionHandler: (() -> Void)?
    private(set) var progress: Double = 0
    private var timer: Timer?
    private var started = CACurrentMediaTime()
    private let callback: (Double) -> Void
    var isRunning: Bool { timer?.isValid == true }
    init(duration: Double?, callback: @escaping (Double) -> Void) {
        self.duration = duration
        self.callback = callback
        super.init()
    }
    deinit { timer?.invalidate() }
    func start() {
        precondition(Thread.isMainThread)
        stop()
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            progress = duration == nil ? 0 : 1
            callback(progress)
            if duration != nil { completionHandler?() }
            return
        }
        started = CACurrentMediaTime()
        let timer = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in self?.tick() }
        timer.tolerance = 0.005
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }
    func stop() { timer?.invalidate(); timer = nil }
    private func tick() {
        let elapsed = CACurrentMediaTime() - started
        if let duration {
            progress = duration > 0 ? min(1, elapsed / duration) : 1
        } else { progress = elapsed * 60 }
        callback(progress)
        if duration != nil && progress >= 1 { stop(); completionHandler?() }
    }
}
