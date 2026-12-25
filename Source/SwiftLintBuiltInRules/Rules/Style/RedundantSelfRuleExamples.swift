import SwiftLintCore

struct RedundantSelfRuleExamples {
    static let nonTriggeringExamples = #examples([
        """
            struct S {
                var x = 0
                init() { self.x = 1 }
                func foo() { self.x = 1 }
            }
            """,
        """
            struct S {
                var x = 0
                func f(_ work: @escaping () -> Void) { work() }
                func g() {
                    f {
                        x = 1
                        f { x = 1 }
                        g()
                    }
                }
            }
            """,
        """
            class C {
                var x = 0
                func f(_ work: @escaping () -> Void) { work() }
                func g() {
                    f { [weak self] in
                        self?.x = 1
                        self?.g()
                        guard let self = self ?? C() else { return }
                        self?.x = 1
                    }
                    C().f { self.x = 1 }
                    f { [weak self] in if let self { x = 1 } }
                }
            }
            """,
        """
            struct S {
                var x = 0, error = 0, exception = 0
                var y: Int?, z: Int?, u: Int, v: Int?, w: Int?
                func f(_ work: @escaping (Int) -> Void) { work() }
                func g(x: Int) {
                    f { u in
                        self.x = x
                        let x = 1
                        self.x = 2
                        if let y, let v {
                            self.y = 3
                            self.v = 1
                        }
                        guard let z else {
                            let v = 4
                            self.x = 5
                            self.v = 6
                            return
                        }
                        self.z = 7
                        while let v { self.v = 8 }
                        for w in [Int]() { self.w = 9 }
                        self.u = u
                        do {} catch { self.error = 10 }
                        do {} catch let exception { self.exception = 11 }
                    }
                }
            }
            """,
        """
            enum E {
                case a(Int)
                case b(Int, Int)
            }
            struct S {
                var x: E = .a(3), y: Int, z: Int
                func f(_ work: @escaping () -> Void) { work() }
                func g(x: Int) {
                    f {
                        switch x {
                        case let .a(y):
                            self.y = 1
                        case .b(let y, var z):
                            self.y = 2
                            self.z = 3
                        }
                    }
                }
            }
            """,
        """
            enum E {
                case a(Int)
                case b(Int, Int)
            }
            struct S {
                var x: E = .a(3), y: Int, z: Int
                func f(_ work: @escaping () -> Void) { work() }
                func g(xs: [E]) {
                    f {
                        if case let .a(y) = x {
                            self.y = y
                        }
                        if case .b(let y, var z) = x {
                            self.y = y
                            self.z = z
                        }
                        while case let .a(y) = x {
                            self.y = y
                        }
                        for case let .b(y, z) in xs {
                            self.y = y
                            self.z = z
                        }
                        guard case let .a(y) = x else { return }
                        self.y = y
                    }
                }
            }
            """,
        """
            class C {
                var a = 0
                init(_ a: Int) {
                    self.a = a
                    f { [weak self] in
                        guard let self else { return }
                        self.a = 1
                    }
                }
                func f(_: () -> Void) {}
            }
            """.asExample(excludeFromDocumentation: true),
        """
            class C {
                var x = 0, y = 0
                init(x: Int) {
                    self.x = x
                    self.y = x + 1
                }
            }
            """.asExample(configuration: ["keep_in_initializers": true]),
        """
            extension String? {
                func foo() -> String {
                    guard let self else { return "" }
                    return self.uppercased()
                }
            }
            """,
        """
            struct S {
                var x = 0, y = 0
                init() {
                    let (x, y) = (1, 2)
                    self.x = x
                    self.y = y
                }
            }
            """.asExample(configuration: ["only_in_closures": false]),
    ])

    static let triggeringExamples = #examples([
        """
            struct S {
                var x = 0
                init() { ↓self.x = 1 }
                func foo() { ↓self.x = 1 }
            }
            """.asExample(configuration: ["only_in_closures": false]),
        """
            struct S {
                var x = 0
                func f(_ work: @escaping () -> Void) { work() }
                func g() {
                    f {
                        ↓self.x = 1
                        if ↓self.x == 1 { ↓self.g() }
                    }
                }
            }
            """,
        """
            class C {
                var x = 0
                func g() {
                    {
                        ↓self.x = 1
                        ↓self.g()
                    }()
                }
            }
            """,
        """
            class C {
                var x = 0
                func f(_ work: @escaping () -> Void) { work() }
                func g() {
                    f { [self] in
                        ↓self.x = 1
                        ↓self.g()
                        f { self.x = 1 }
                    }
                }
            }
            """,
        """
            class C {
                var x = 0
                func f(_ work: @escaping () -> Void) { work() }
                func g() {
                    f { [unowned self] in ↓self.x = 1 }
                    f { [self = self] in ↓self.x = 1 }
                    f { [s = self] in s.x = 1 }
                }
            }
            """,
        """
            struct S {
                var x = 0
                var y: Int?, z: Int?, v: Int?, w: Int?
                func f(_ work: @escaping () -> Void) { work() }
                func g(w: Int, _ v: Int) {
                    f {
                        self.w = 1
                        ↓self.x = 2
                        if let y { ↓self.x = 3 }
                        else { ↓self.y = 3 }
                        guard let z else {
                            ↓self.z = 4
                            ↓self.x = 5
                            return
                        }
                        ↓self.y = 6
                        while let y { ↓self.x = 7 }
                        for y in [Int]() { ↓self.x = 8 }
                        self.v = 9
                        do {
                            let x = 10
                            self.x = 11
                        }
                        ↓self.x = 12
                    }
                }
            }
            """,
        """
            struct S {
                func f(_ work: @escaping () -> Void) { work() }
                func g() {
                    f { let g = ↓self.g() }
                }
            }
            """.asExample(excludeFromDocumentation: true),
        """
            extension E {
                static func f(_ work: @escaping () -> Void) { work() }
                func g() { Self.f { self.g() } }
                struct S {
                    func g() { E.f { ↓self.g() } }
                }
            }
            """.asExample(excludeFromDocumentation: true),
        """
            class C {
                var x = 0
                func f(_ work: @escaping () -> Void) { work() }
                func g() {
                    f({ [weak self] in
                        self?.x = 1
                        guard let self else { return }
                        ↓self.x = 1
                    })
                    f { [weak self] in
                        self?.x = 1
                        if let self = self { ↓self.x = 1 }
                        self?.x = 1
                    }
                    f { [weak self] in
                        self?.x = 1
                        while let self { ↓self.x = 1 }
                        self?.x = 1
                    }
                }
            }
            """,
        """
            class C {
                var x = 0
                private lazy var c1: Int = {
                    ↓self.x = 1
                    let f = { self.x = 2 }
                    let g = { [self] in ↓self.x = 3 }
                    return 2
                }()
                private lazy var c2: Int = { [weak self] in
                    guard let self else { return 0 }
                    ↓self.x = 1
                    let f = { self.x = 2 }
                    return 2
                }()
            }
            """.asExample(excludeFromDocumentation: true),
        """
            extension String {
                func foo() -> String { ↓self.uppercased() }
            }
            """.asExample(configuration: ["only_in_closures": false]),
        """
            enum E {
                case a(Int)
            }
            struct S {
                var x: E = .a(3), y: Int, z: Int
                func f(_ work: @escaping () -> Void) { work() }
                func g() {
                    f {
                        if case let .a(y) = x {
                            ↓self.z = y
                        }
                    }
                }
            }
            """,
    ])

    static let corrections = #corrections([
        """
            struct S {
                var x = 0
                func f(_ work: @escaping () -> Void) { work() }
                func g() {
                    f {
                        ↓self.x = 1
                        if ↓self.x == 1 { ↓self.g() }
                    }
                }
            }
            """: """
                struct S {
                    var x = 0
                    func f(_ work: @escaping () -> Void) { work() }
                    func g() {
                        f {
                            x = 1
                            if x == 1 { g() }
                        }
                    }
                }
                """,
        """
            struct S {
                var x = 0, y = 0
                init(x: Int) {
                    self.x = x
                    ↓self.y = 1
                }
            }
            """.asExample(configuration: ["only_in_closures": false]): """
                struct S {
                    var x = 0, y = 0
                    init(x: Int) {
                        self.x = x
                        y = 1
                    }
                }
                """,
    ])
}
