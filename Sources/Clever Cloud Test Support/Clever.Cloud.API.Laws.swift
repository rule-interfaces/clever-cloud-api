public import Clever_Cloud

extension Clever.Cloud.API {
    public enum Laws {}
}

extension Clever.Cloud.API.Laws {
    public static func locates(
        _ addon: Clever.Cloud.Addon.Name,
        linkedTo application: Clever.Cloud.Application.ID,
        with api: some Clever.Cloud.API.Interface
    ) throws(Clever.Cloud.Failure) -> Swift.Bool {
        try api.locate(addon) == api.address(of: addon, linkedTo: application)
    }
}
