#if Release
    public import Clever_Cloud
    public import Release_Server

    extension Release.Server.Host {
        public static func clever(
            _ cloud: Clever.Cloud.API,
            application: Clever.Cloud.Application,
            folder: Path::Path,
            program: Process.Program,
            write: @escaping @Sendable (_ text: Swift.String, _ path: Path::Path) throws(Release.Server.Cause) -> Void,
            read: @escaping @Sendable (_ path: Path::Path) -> Swift.String?
        ) -> Self {
            let given = folder
            let own: @Sendable () throws(Release.Server.Cause) -> Path::Path = { () throws(Release.Server.Cause) in
                guard let linked = read(given / (".clever.json" as Path::Path)), !linked.contains("\"\(application.id)\"") else { return given }
                guard let beside = Path::Path(checking: "\(given.string).\(application.name)") else { throw .init("no folder can be named for \(application.name)") }
                return beside
            }
            return Self(
                running: { _ in
                    do throws(Release.Server.Cause) {
                        return read(try own() / ("Dockerfile" as Path::Path)).flatMap(Clever.Cloud.Application.image(in:))
                    } catch {
                        return nil
                    }
                },
                deploy: { input throws(Release.Server.Cause) in
                    let folder = try own()
                    let dockerfile: Path::Path = folder / ("Dockerfile" as Path::Path)
                    let link: Path::Path = folder / (".clever.json" as Path::Path)
                    try write(application.dockerfile(input.image), dockerfile)
                    let git = ["git", "-C", folder.string]
                    let run = { (arguments: [Swift.String]) throws(Release.Server.Cause) -> Process.Output in
                        let ran = program.run(arguments)
                        guard ran.succeeded else { throw Release.Server.Cause(ran.said.isEmpty ? ran.exit : "\(ran.said)\n\(ran.exit)") }
                        return ran
                    }
                    if !program.run(git + ["rev-parse", "--git-dir"]).succeeded {
                        _ = try run(["git", "init", "--quiet", "--initial-branch", "main", folder.string])
                    }
                    if read(link) == nil {
                        do throws(Clever.Cloud.Failure) {
                            try cloud.link(application, in: folder)
                        } catch {
                            throw Release.Server.Cause(error.description)
                        }
                    }
                    _ = program.run(git + ["config", "http.postBuffer", "157286400"])
                    _ = try run(git + ["add", "Dockerfile"])
                    if !program.run(git + ["diff", "--cached", "--quiet"]).succeeded {
                        _ = try run(git + ["commit", "--quiet", "--message", "Deploy \(input.image)"])
                    }
                    let head = Swift.String(program.run(git + ["rev-parse", "HEAD"]).output.trimming(where: \.isWhitespace))
                    guard let commit = Git.Object.ID(rawValue: head) else { throw .init("the deploy repository \(folder) has no commit") }
                    return .init(commit: commit, said: cloud.deploy(from: folder))
                },
                deployments: { _ throws(Release.Server.Cause) in
                    let listed: [Clever.Cloud.Deployment]
                    do throws(Clever.Cloud.Failure) {
                        listed = try cloud.activity(of: application.id)
                    } catch {
                        throw Release.Server.Cause(error.description)
                    }
                    return listed.map { deployment in
                        let state: Release.Server.Deployment.State =
                            switch deployment.state {
                            case .working: .working
                            case .running: .running
                            case .failed(let said): .failed(said)
                            }
                        return .init(id: deployment.id.retag(Release.Server.Deployment.self), commit: deployment.commit, state: state)
                    }
                },
                address: { input throws(Release.Server.Cause) in
                    let address: Swift.String
                    do throws(Clever.Cloud.Failure) {
                        address = try cloud.address(of: input.addon.retag(Clever.Cloud.Addon.ID.self), linkedTo: application.id)
                    } catch {
                        throw Release.Server.Cause(error.description)
                    }
                    return try Release.Server.Database.Address(address)
                },
                database: { input throws(Release.Server.Cause) in
                    let address: Swift.String
                    do throws(Clever.Cloud.Failure) {
                        address = try cloud.locate(input.addon.retag(Clever.Cloud.Addon.ID.self))
                    } catch {
                        throw Release.Server.Cause(error.description)
                    }
                    return try Release.Server.Database.Address(address)
                }
            )
        }
    }
#endif
