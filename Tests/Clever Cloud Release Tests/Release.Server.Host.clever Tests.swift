#if Release
    import Clever_Cloud
    import Clever_Cloud_Release
    import Path
    import Release_Server
    import Synchronization
    import Testing

    @Suite
    struct `Release.Server.Host.clever Tests` {
        static let head = Swift.String(repeating: "c1", count: 20)

        static let folder: Path::Path = "/r/deploy"

        static var programs: Path::Path {
            let tests: Path::Path? = Path::Path(checking: #filePath)?.parent?.parent
            let fixtures: Path::Path = "Fixtures/Programs"
            return tests.map { $0 / fixtures } ?? fixtures
        }

        static func words(_ configuration: Process.Spawn.Configuration) -> [Swift.String] {
            guard configuration.executable != "/usr/bin/env" else { return Swift.Array(configuration.arguments.dropFirst()) }
            let file = configuration.executable.split { $0 == "/" || $0 == "\\" }.last ?? ""
            return [Swift.String(file.prefix { $0 != "." })] + configuration.arguments
        }

        static let application = Clever.Cloud.Application(id: "app_1", name: "product")

        final class World: Sendable {
            // SAFETY: a Mutex, not an actor: it guards only short appends and reads of this record, none across an await; no atomic holds a collection.
            let lines = Mutex<[Swift.String]>([])
            // SAFETY: a Mutex, not an actor: it guards only short writes and reads of these files, none across an await; no atomic holds a dictionary.
            let files = Mutex<[Swift.String: Swift.String]>([:])

            func host(failing: Swift.String? = nil) -> Release.Server.Host {
                let program = Process.Program(
                    running: .init { input throws(Process.Error) in
                        let line = `Release.Server.Host.clever Tests`.words(input.configuration).joined(separator: " ")
                        self.lines.withLock { $0.append(line) }
                        let failed = failing.map { line.contains($0) } ?? false
                        let text =
                            if line.hasSuffix("rev-parse HEAD") {
                                `Release.Server.Host.clever Tests`.head
                            } else if line.hasPrefix("clever activity") {
                                #"[{"uuid":"deployment_1","state":"FAIL","commit":"\#(`Release.Server.Host.clever Tests`.head)"}]"#
                            } else if line.hasPrefix("clever service") {
                                #"{"addons":[{"id":"addon_1","name":"product-db"}]}"#
                            } else if line.hasPrefix("clever addon list") {
                                #"[{"addonId":"addon_1","name":"product-db"}]"#
                            } else if line.hasPrefix("clever addon env addon_1") {
                                #"{"POSTGRESQL_ADDON_URI":"postgres://me:s3cret@db.example/x"}"#
                            } else {
                                ""
                            }
                        return Process.Output(status: .exited(code: failed ? 1 : 0), stdout: Swift.Array((failed ? "" : text).utf8), stderr: [])
                    },
                    path: [`Release.Server.Host.clever Tests`.programs]
                )
                return .clever(
                    .process(program),
                    application: `Release.Server.Host.clever Tests`.application,
                    folder: `Release.Server.Host.clever Tests`.folder,
                    program: program,
                    write: { text, path throws(Release.Server.Cause) in self.files.withLock { $0[path.string] = text } },
                    read: { path in self.files.withLock { $0[path.string] } }
                )
            }
        }

        static func image() throws -> OCI.Distribution.Reference {
            try OCI.Distribution.Reference("ghcr.io/owner/product@sha256:" + Swift.String(repeating: "ab", count: 32))
        }

        @Test
        func `the deploy repository names the image by its digest`() throws {
            let image = try Self.image()
            let dockerfile = Self.application.dockerfile(image)
            #expect(Clever.Cloud.Application.image(in: dockerfile) == image)
        }

        @Test
        func `the address of the server's database is Clever Cloud's, and is not shown`() throws {
            let address = try World().host().address(of: "product-db")
            #expect("\(address)" == "(a database's address, not shown)")
            #expect(throws: Release.Server.Cause("the application has 0 add-ons named other; its add-ons: product-db")) { try World().host().address(of: "other") }
            #expect(throws: Release.Server.Cause("clever addon env gave no variables of product-db: exit status 1")) {
                try World().host(failing: "addon env").address(of: "product-db")
            }
        }

        @Test
        func `a database is found by its name in the whole account`() throws {
            let address = try World().host().database(named: "product-db")
            #expect("\(address)" == "(a database's address, not shown)")
            #expect(throws: Release.Server.Cause("the account has 0 add-ons named other; its add-ons: product-db")) {
                try World().host().database(named: "other")
            }
        }

        @Test
        func `a deploy writes the image, links the folder once and hands the commit over`() throws {
            let world = World()
            let host = world.host()
            #expect(host.running() == nil)
            let image = try Self.image()
            let handover = try host.deploy(image)
            #expect(handover.commit.description == Self.head)
            #expect(host.running() == image)
            let lines = world.lines.withLock { $0 }
            #expect(lines.contains("clever link app_1 --alias product"))
            #expect(lines.contains("git -C \(Self.folder.string) add Dockerfile"))
            #expect(lines.last?.hasPrefix("clever deploy") == true)
        }

        @Test
        func `a folder linked to another application is left to it, and one linked to this application is used again`() throws {
            let image = try Self.image()
            for (linked, folder) in [("app_2", "/r/deploy.product"), ("app_1", "/r/deploy")] {
                let world = World()
                world.files.withLock {
                    $0["/r/deploy/.clever.json"] = #"{"apps":[{"app_id":"\#(linked)"}]}"#
                    $0["/r/deploy/Dockerfile"] = "FROM another"
                }
                let host = world.host()
                #expect((host.running() == nil) == (linked == "app_2"))
                _ = try host.deploy(image)
                #expect(host.running() == image)
                #expect((world.files.withLock { $0["/r/deploy/Dockerfile"] } == "FROM another") == (linked == "app_2"))
                #expect(world.lines.withLock { $0 }.contains("git -C \(folder) add Dockerfile"))
            }
        }

        @Test
        func `a refused link stops the deploy with what was said`() throws {
            let image = try Self.image()
            #expect(throws: Release.Server.Cause("exit status 1")) { try World().host(failing: "clever link").deploy(image) }
            #expect(throws: Release.Server.Cause("exit status 1")) { try World().host(failing: "add Dockerfile").deploy(image) }
        }

        @Test
        func `the host's deployments are the application's`() throws {
            let deployments = try World().host().deployments()
            #expect(deployments == [.init(id: "deployment_1", commit: try Git.Object.ID(Self.head), state: .failed("FAIL"))])
            #expect(throws: Release.Server.Cause("exit status 1")) { try World().host(failing: "activity").deployments() }
        }
    }
#endif
