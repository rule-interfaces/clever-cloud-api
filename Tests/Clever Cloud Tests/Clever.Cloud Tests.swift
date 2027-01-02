import Clever_Cloud
import Clever_Cloud_Test_Support
import Path
import Synchronization
import Testing

@Suite
struct `Clever.Cloud Tests` {
    static let commits = ["c1", "c2", "c3"].map { Swift.String(repeating: $0, count: 20) }

    static let activity = """
        [{"uuid":"deployment_1","date":1,"state":"OK","action":"DEPLOY","commit":"\(commits[0])","cause":"Git"},
         {"uuid":"deployment_2","date":2,"state":"FAIL","action":"DEPLOY","commit":"\(commits[1])","cause":"Git"},
         {"uuid":"deployment_3","date":3,"state":"WIP","action":"DEPLOY","commit":"\(commits[2])","cause":"Git"}]
        """

    static var programs: Path::Path {
        let tests: Path::Path? = Path::Path(checking: #filePath)?.parent?.parent
        let fixtures: Path::Path = "Fixtures/Programs"
        return tests.map { $0 / fixtures } ?? fixtures
    }

    static let application = Clever.Cloud.Application(id: "app_1", name: "product")

    final class Calls: Sendable {
        // SAFETY: a Mutex, not an actor: it guards only short appends and reads of this record, none across an await; no atomic holds a collection.
        let seen = Mutex<[Process.Spawn.Configuration]>([])

        func program(_ code: Swift.Int32 = 0, saying text: Swift.String = "") -> Process.Program {
            Process.Program(
                running: .init { input throws(Process.Error) in
                    self.seen.withLock { $0.append(input.configuration) }
                    return Process.Output(status: .exited(code: code), stdout: Swift.Array(text.utf8), stderr: [])
                },
                path: [`Clever.Cloud Tests`.programs]
            )
        }

        var lines: [[Swift.String]] { seen.withLock { $0.map(Self.words) } }

        static func words(_ configuration: Process.Spawn.Configuration) -> [Swift.String] {
            guard configuration.executable != "/usr/bin/env" else { return Swift.Array(configuration.arguments.dropFirst()) }
            let file = configuration.executable.split { $0 == "/" || $0 == "\\" }.last ?? ""
            return [Swift.String(file.prefix { $0 != "." })] + configuration.arguments
        }

        var folders: [Path::Path?] { seen.withLock { $0.map(\.directory) } }
    }

    @Test
    func `the activity is read as deployments: OK runs, WIP deploys, any other state stopped it`() throws {
        let commits = try Self.commits.map { try Git.Object.ID($0) }
        #expect(
            Clever.Cloud.Deployment.listed(Self.activity) == [
                .init(id: "deployment_1", commit: commits[0], state: .running),
                .init(id: "deployment_2", commit: commits[1], state: .failed("FAIL")),
                .init(id: "deployment_3", commit: commits[2], state: .working),
            ]
        )
        #expect(Clever.Cloud.Deployment.listed("Error: not logged in") == nil)
    }

    @Test
    func `the activity is asked by the application's id, from no folder`() throws {
        let calls = Calls()
        let deployments = try Clever.Cloud.API.process(calls.program(saying: "[]")).activity(of: "app_1")
        #expect(deployments.isEmpty)
        #expect(calls.lines == [["clever", "activity", "--app", "app_1", "--format", "json"]])
        #expect(calls.folders == [nil])
    }

    @Test
    func `an activity that is refused or no list throws what was said`() {
        let refused = Clever.Cloud.API.process(Calls().program(1, saying: "not logged in"))
        #expect(throws: Clever.Cloud.Failure("not logged in\nexit status 1")) { try refused.activity(of: "app_1") }
        let prose = Clever.Cloud.API.process(Calls().program(saying: "hello"))
        #expect(throws: Clever.Cloud.Failure("clever activity answered no list of deployments:\nhello")) { try prose.activity(of: "app_1") }
    }

    @Test
    func `a folder is linked to the application under its name`() throws {
        let calls = Calls()
        try Clever.Cloud.API.process(calls.program()).link(Self.application, in: "/r/deploy")
        #expect(calls.lines == [["clever", "link", "app_1", "--alias", "product"]])
        #expect(calls.folders == ["/r/deploy"])
        #expect(throws: Clever.Cloud.Failure("exit status 1")) {
            try Clever.Cloud.API.process(calls.program(1)).link(Self.application, in: "/r/deploy")
        }
    }

    @Test
    func `a deploy says what was said, and its exit when it failed`() {
        let calls = Calls()
        #expect(Clever.Cloud.API.process(calls.program(saying: "started")).deploy(from: "/r/deploy") == "started")
        #expect(Clever.Cloud.API.process(calls.program(1, saying: "refused")).deploy(from: "/r/deploy") == "refused\nexit status 1")
        #expect(calls.lines.first == ["clever", "deploy", "--force", "--quiet", "--exit-on", "deploy-start", "--same-commit-policy", "rebuild"])
    }

    static let service = #"{"addons":[{"id":"addon_1","realId":"postgresql_1","name":"product-db","isLinked":true},{"id":"addon_2","realId":"cellar_1","name":"films"}]}"#

    static func cloud(_ calls: Calls = Calls(), service: Swift.String = service, variables: Swift.String, _ code: Swift.Int32 = 0) -> Clever.Cloud.API {
        .process(
            Process.Program(
                running: .init { input throws(Process.Error) in
                    calls.seen.withLock { $0.append(input.configuration) }
                    let listing = input.configuration.arguments.contains("service") || input.configuration.arguments.contains("list")
                    let text = listing ? service : variables
                    return Process.Output(status: .exited(code: listing ? 0 : code), stdout: Swift.Array(text.utf8), stderr: Swift.Array(text.utf8))
                },
                path: ["/usr/bin"]
            )
        )
    }

    @Test
    func `the address of an add-on is asked by its name among those of the application`() throws {
        let calls = Calls()
        let cloud = Self.cloud(calls, variables: #"{"POSTGRESQL_ADDON_DB":"x","POSTGRESQL_ADDON_URI":"postgres://me:s3cret@db.example/x"}"#)
        #expect(try cloud.address(of: "product-db", linkedTo: "app_1") == "postgres://me:s3cret@db.example/x")
        #expect(
            calls.lines == [
                ["clever", "service", "--app", "app_1", "--only-addons", "--format", "json"],
                ["clever", "addon", "env", "addon_1", "--format", "json"],
            ]
        )
    }

    @Test
    func `an add-on that is not linked is refused with the names that are`() {
        #expect(throws: Clever.Cloud.Failure("the application has 0 add-ons named other-db; its add-ons: product-db, films")) {
            try Self.cloud(variables: "").address(of: "other-db", linkedTo: "app_1")
        }
        #expect(throws: Clever.Cloud.Failure("the application has 0 add-ons named other-db; its add-ons: none")) {
            try Self.cloud(service: #"{"addons":[]}"#, variables: "").address(of: "other-db", linkedTo: "app_1")
        }
        #expect(throws: Clever.Cloud.Failure.self) { try Self.cloud(service: "not logged in", variables: "").address(of: "product-db", linkedTo: "app_1") }
        #expect(throws: Clever.Cloud.Failure("exit status 1")) {
            try Clever.Cloud.API.process(Calls().program(1)).address(of: "product-db", linkedTo: "app_1")
        }
    }

    @Test
    func `an add-on that no application of the release holds is found by its name in the account`() throws {
        let calls = Calls()
        let account = #"[{"addonId":"addon_1","name":"product-db"},{"addonId":"addon_2","name":"twice"},{"addonId":"addon_3","name":"twice"}]"#
        let cloud = Self.cloud(calls, service: account, variables: #"{"POSTGRESQL_ADDON_URI":"postgres://me:s3cret@db.example/x"}"#)
        #expect(try cloud.locate("product-db") == "postgres://me:s3cret@db.example/x")
        #expect(calls.lines == [["clever", "addon", "list", "--format", "json"], ["clever", "addon", "env", "addon_1", "--format", "json"]])
        #expect(throws: Clever.Cloud.Failure("the account has 2 add-ons named twice; its add-ons: product-db, twice, twice")) { try cloud.locate("twice") }
        #expect(throws: Clever.Cloud.Failure("the account has 0 add-ons named other-db; its add-ons: product-db, twice, twice")) { try cloud.locate("other-db") }
    }

    @Test
    func `a linked add-on has one address, asked of its application or of the account`() throws {
        let listing = #"{"addons":[{"id":"addon_1","name":"product-db"}]}"#
        let account = #"[{"addonId":"addon_1","name":"product-db"}]"#
        let cloud = Clever.Cloud.API.process(
            Process.Program(
                running: .init { input throws(Process.Error) in
                    let arguments = input.configuration.arguments
                    let text = arguments.contains("service") ? listing : arguments.contains("list") ? account : #"{"POSTGRESQL_ADDON_URI":"postgres://db.example/x"}"#
                    return Process.Output(status: .exited(code: 0), stdout: Swift.Array(text.utf8), stderr: [])
                },
                path: ["/usr/bin"]
            )
        )
        #expect(try Clever.Cloud.API.Laws.locates("product-db", linkedTo: "app_1", with: cloud))
    }

    @Test
    func `variables that cannot be read are refused, and none is shown`() {
        #expect(throws: Clever.Cloud.Failure("clever addon env gave no variables of product-db: exit status 1")) {
            try Self.cloud(variables: "postgres://me:s3cret@db.example/x", 1).address(of: "product-db", linkedTo: "app_1")
        }
        for variables in [#"POSTGRESQL_ADDON_URI="postgres://me:s3cret@db.example/x""#, #"{"POSTGRESQL_ADDON_PASSWORD":"s3cret"}"#, #"{"POSTGRESQL_ADDON_URI":""}"#] {
            #expect(throws: Clever.Cloud.Failure("the variables of product-db hold no POSTGRESQL_ADDON_URI; none is shown")) {
                try Self.cloud(variables: variables).address(of: "product-db", linkedTo: "app_1")
            }
        }
    }
}
