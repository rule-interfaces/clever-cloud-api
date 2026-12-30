public import Interface
public import Path
public import Process
public import Process_Interface

extension Clever.Cloud {
    @Interface(inputConformances: ["Swift.Sendable"])
    public struct API: API.Interface, Sendable {
        public protocol Interface {
            func link(_ application: Clever.Cloud.Application, in folder: Path::Path) throws(Clever.Cloud.Failure)

            func deploy(from folder: Path::Path) -> Swift.String

            func address(of addon: Clever.Cloud.Addon.Name, linkedTo application: Clever.Cloud.Application.ID) throws(Clever.Cloud.Failure) -> Swift.String

            func locate(_ addon: Clever.Cloud.Addon.Name) throws(Clever.Cloud.Failure) -> Swift.String

            func activity(of application: Clever.Cloud.Application.ID) throws(Clever.Cloud.Failure) -> [Clever.Cloud.Deployment]
        }
    }
}

extension Clever.Cloud.API {
    public static func process(_ program: Process.Program) -> Self {
        Self(
            link: { input throws(Clever.Cloud.Failure) in
                let linked = program.run(
                    ["clever", "link", input.application.id.underlying, "--alias", input.application.name.underlying],
                    in: input.folder
                )
                guard linked.succeeded else { throw Clever.Cloud.Failure(linked) }
            },
            deploy: { input in
                let deployed = program.run(
                    ["clever", "deploy", "--force", "--quiet", "--exit-on", "deploy-start", "--same-commit-policy", "rebuild"],
                    in: input.folder
                )
                return deployed.said + (deployed.succeeded ? "" : "\n\(deployed.exit)")
            },
            address: { input throws(Clever.Cloud.Failure) in
                let listed = program.run(["clever", "service", "--app", input.application.underlying, "--only-addons", "--format", "json"])
                guard listed.succeeded else { throw Clever.Cloud.Failure(listed) }
                guard let linked = Clever.Cloud.Addon.linked(listed.output) else {
                    throw Clever.Cloud.Failure("clever service answered no list of add-ons:\n\(listed.said)")
                }
                return try address(of: input.addon, among: linked, of: "the application", by: program)
            },
            locate: { input throws(Clever.Cloud.Failure) in
                let listed = program.run(["clever", "addon", "list", "--format", "json"])
                guard listed.succeeded else { throw Clever.Cloud.Failure(listed) }
                guard let all = Clever.Cloud.Addon.listed(listed.output) else {
                    throw Clever.Cloud.Failure("clever addon list answered no list of add-ons:\n\(listed.said)")
                }
                return try address(of: input.addon, among: all, of: "the account", by: program)
            },
            activity: { input throws(Clever.Cloud.Failure) in
                let listed = program.run(["clever", "activity", "--app", input.application.underlying, "--format", "json"])
                guard listed.succeeded else { throw Clever.Cloud.Failure(listed) }
                guard let deployments = Clever.Cloud.Deployment.listed(listed.output) else {
                    throw Clever.Cloud.Failure("clever activity answered no list of deployments:\n\(listed.said)")
                }
                return deployments
            }
        )
    }

    private static func address(
        of name: Clever.Cloud.Addon.Name,
        among addons: [Clever.Cloud.Addon],
        of owner: Swift.String,
        by program: Process.Program
    ) throws(Clever.Cloud.Failure) -> Swift.String {
        let named = addons.filter { $0.name == name }
        guard named.count == 1, let id = named.first?.id else {
            let names = addons.map(\.name.underlying).joined(separator: ", ")
            throw Clever.Cloud.Failure("\(owner) has \(named.count) add-ons named \(name.underlying); its add-ons: \(names.isEmpty ? "none" : names)")
        }
        let read = program.run(["clever", "addon", "env", id.underlying, "--format", "json"])
        guard read.succeeded else { throw Clever.Cloud.Failure("clever addon env gave no variables of \(name.underlying): \(read.exit)") }
        guard let address = Clever.Cloud.Addon.address(in: read.output) else {
            throw Clever.Cloud.Failure("the variables of \(name.underlying) hold no \(Clever.Cloud.Addon.variable); none is shown")
        }
        return address
    }
}
