//
//  Notification+InspectorEX.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 10/13/24.
//  Copyright © 2024 crazypoo. All rights reserved.
//

import UIKit
#if SWIFT_PACKAGE
import PToolsUIFoundation
#endif

public extension Notification {
    
    /// This property contains information about the keyboard animation, if applicable.
    var keyboardAnimationInfo: KeyboardAnimationInfo? {
        guard let snapshot = PTKeyboardAnimationSnapshot(notification: self) else { return nil }
        
        return KeyboardAnimationInfo(
            duration: snapshot.duration,
            keyboardFrame: snapshot.keyboardFrame,
            curve: snapshot.curve
        )
    }
    
}
