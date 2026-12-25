import TestFlows

@main
enum ThreadsTestsMain {
    static func main() async {
        await TestFlowCLI.run(ThreadsFlows.suite)
    }
}

enum ThreadsFlows {
    static var suite: TestSuite { TestSuite("threads", title: "Threads", tests: flows) }

    static var flows: [Test] {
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
