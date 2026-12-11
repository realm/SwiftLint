import SwiftLintCore

internal struct UnhandledThrowingTaskRuleExamples {
    static let nonTriggeringExamples = #examples([
        """
        Task<Void, Never> {
          try await myThrowingFunction()
        }
        """,
        """
        Task {
          try? await myThrowingFunction()
        }
        """,
        """
        Task {
          try! await myThrowingFunction()
        }
        """,
        """
        Task<Void, String> {
          let text = try myThrowingFunction()
          return text
        }
        """,
        """
        Task {
          do {
            try myThrowingFunction()
          } catch let e {
            print(e)
          }
        }
        """,
        """
        func someFunction() throws {
          Task {
            anotherFunction()
            do {
              try myThrowingFunction()
            } catch {
              print(error)
            }
          }

          try something()
        }
        """,
        """
        let task = Task {
          try await myThrowingFunction()
        }
        """,
        """
        var task = Task {
          try await myThrowingFunction()
        }
        """,
        """
        try await Task {
          try await myThrowingFunction()
        }.value
        """,
        """
        executor.task = Task {
          try await isolatedOpen(.init(executor.asUnownedSerialExecutor()))
        }
        """,
        """
        let result = await Task {
          throw CancellationError()
        }.result
        """,
        """
        func makeTask() -> Task<String, Error> {
          return Task {
            try await someThrowingFunction()
          }
        }
        """,
        """
        func makeTask() -> Task<String, Error> {
          // Implicit return
          Task {
            try await someThrowingFunction()
          }
        }
        """,
        """
        Task {
          return Result {
              try someThrowingFunc()
          }
        }
        """,
        """
        Task {
          await toOptional(closure: { try await exec() })
        }
        """,
        "Task(operation: { await toOptional(closure: { try await exec() }) })"
            .asExample(excludeFromDocumentation: true),
        """
        Task {
          let result = try? logPerformance {
            try throwingFunc()
          }
        }
        """,
        "Task { do { try throwingFunc() } catch { await toOptional(closure: { try await exec() }) } }"
            .asExample(excludeFromDocumentation: true),
        "Task { Task.detached { try await exec() } }".asExample(excludeFromDocumentation: true),
        "Task { try? save(Result { [value = try throwingFunc()] in value }) }"
            .asExample(excludeFromDocumentation: true),
        "Task { try! save(Result { [value = try throwingFunc()] in value }) }"
            .asExample(excludeFromDocumentation: true),
        """
        Task {
          func helper() throws { try throwingFunc() }
          try? helper()
        }
        """,
        """
        Task {
          struct Local { func run() throws { try throwingFunc() } }
          try? Local().run()
        }
        """,
        """
        Task {
          var value: Int { get throws { try throwingFunc() } }
          _ = try? value
        }
        """,
    ])

    static let triggeringExamples = #examples([
        """
        ↓Task {
          try await myThrowingFunction()
        }
        """,
        """
        ↓Task {
          let text = try myThrowingFunction()
          return text
        }
        """,
        """
        ↓Task {
          do {
            try myThrowingFunction()
          }
        }
        """,
        """
        ↓Task {
          do {
            try myThrowingFunction()
          } catch let e as FooError {
            print(e)
          }
        }
        """,
        """
        ↓Task {
          do {
            throw FooError.bar
          }
        }
        """,
        """
        ↓Task {
          throw FooError.bar
        }
        """,
        """
        ↓Task<_, _> {
          throw FooError.bar
        }
        """,
        """
        ↓Task<Void,_> {
          throw FooError.bar
        }
        """,
        """
        ↓Task {
          do {
            try foo()
          } catch {
            try bar()
          }
        }
        """,
        """
        ↓Task {
          do {
            try foo()
          } catch {
            throw BarError()
          }
        }
        """,
        """
        func doTask() {
          ↓Task {
            try await someThrowingFunction()
          }
        }
        """,
        """
        ↓Task {
          try [1].map { try throwingFunc() }
        }
        """,
        """
        Task {
          ↓Task {
            try await exec()
          }
        }
        """,
        "↓Task(operation: { try await exec() })".asExample(excludeFromDocumentation: true),
        "↓Task { let closure = { [value = try throwingFunc()] in value } }"
            .asExample(excludeFromDocumentation: true),
        "↓Task(operation: ({ try await exec() }))".asExample(excludeFromDocumentation: true),
        """
        ↓Task(operation: { try await exec() } as @Sendable () async throws -> Void)
        """.asExample(excludeFromDocumentation: true),
        """
        ↓Task {
          func helper() throws { try throwingFunc() }
          try helper()
        }
        """.asExample(excludeFromDocumentation: true),
        """
        Task {
          func helper() { ↓Task { try await exec() } }
        }
        """.asExample(excludeFromDocumentation: true),
    ])
}
