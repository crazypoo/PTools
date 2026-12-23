//
//  PTRouteViewController.swift
//  PooTools_Example
//
//  Created by 邓杰豪 on 7/11/23.
//  Copyright © 2023 crazypoo. All rights reserved.
//

import UIKit
import ptools
import PooTools
import PooToolsRouter

struct PTRouterExampleModel:PTRoutableParams {
    typealias Target = PTRouteViewController
    let foo:String
    let poo:String

    func toDictionary() -> [String : any Sendable] {
        ["foo":foo,"poo":poo]
    }
}

typealias PTRouteHandler = (_ value:String) -> Void

class PTRouteViewController: PTBaseViewController,@MainActor PTRoutableStaticController {
    typealias Params = PTRouterExampleModel

    var id = ""
    required init(routerParams: [String : any Any & Sendable]) {
        self.id = (routerParams["foo"] as? String) ?? ""
        super.init(nibName: nil, bundle: nil)
    }
    
    @MainActor required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    var viewModels:PTRouterExampleModel?
    var handle:PTRouteHandler?
    
    override func viewDidLoad() {
        super.viewDidLoad()

        // Do any additional setup after loading the view.
        
        if viewModels != nil {
            PTNSLogConsole(">>>>>>>\(viewModels!.poo)")
        }
        
        PTGCDManager.shared.delayOnMain(time: 2) {
            self.handle?("OKOK")
        }
    }
}

extension PTRouteViewController:@MainActor PTRouterable {
    
    static var priority: UInt {
        PTRouterDefaultPriority
    }
    
    static var patternString: [String] {
        ["ptools://routerTest"]
    }
}
