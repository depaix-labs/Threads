import TestFlows

@main
enum ThreadsTestsMain {
    static func main() async {
        await TestFlowCLI.run(suite: ThreadsFlows.self)
    }
}

enum ThreadsFlows: TestFlowRegistry {
    static let title = "Threads"

    static var flows: [TestFlow] {
        [
            rankFlow,
            valueFlow,
            validationFlow,
            derivedFlow,
            moveFlow,
            itemFlow,
            accessFlow,
            shareFlow,
            writeFlow,
            errorFlow,
        ]
    }
}
