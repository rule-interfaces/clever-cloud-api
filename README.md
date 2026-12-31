# clever-cloud-api

An unofficial interface for the Clever Cloud API. Not affiliated with or endorsed by Clever Cloud.

Clever Cloud's API, for Swift

Class: composition.

Licence: AGPL 3.0 only, or the [commercial licence](https://rule.codes/licence), from €2,000 a year.

## Install

- `.package(url: "https://github.com/rule-interfaces/clever-cloud-api", branch: "main")`
- `.product(name: "Clever Cloud", package: "clever-cloud-api")`
- `.product(name: "Clever Cloud Release", package: "clever-cloud-api")`, which needs `traits: ["Release"]` on the `.package` line

Module `Async` here has the same name as the one of vapor/core; to use both, write:

`.product(name: "Async", package: "core", moduleAliases: ["Async": "VaporAsync"])`

Module `Either` here has the same name as the one of pointfreeco/swift-prelude; to use both, write:

`.product(name: "Either", package: "swift-prelude", moduleAliases: ["Either": "PointFreeEither"])`

Module `Path` here has the same name as the one of mxcl/path.swift; to use both, write:

`.product(name: "Path", package: "path.swift", moduleAliases: ["Path": "MXPath"])`

Module `Path` here has the same name as the one of mxcl/swift-sh, and no alias is known to build both into one app.

Module `Storage` here has the same name as the one of supabase/supabase-swift; to use both, write:

`.product(name: "Storage", package: "supabase-swift", moduleAliases: ["Storage": "SupabaseStorage"])`

Module `Tagged` here has the same name as the one of pointfreeco/swift-tagged; to use both, write:

`.product(name: "Tagged", package: "swift-tagged", moduleAliases: ["Tagged": "PointFreeTagged"])`

Module `XML` here has the same name as the one of apple/swift-mmio, and no alias is known to build both into one app.

## Products

- `Clever Cloud` (library)
- `Clever Cloud Release` (library)

## Traits

- `Release`

## Platforms

- macOS 27
- iOS 27
- tvOS 27
- watchOS 27
- visionOS 27

## Interface

### Clever_Cloud

- `Clever` (enum)
- `Clever.Cloud` (enum)
- `Clever.Cloud.API` (struct)
- `Clever.Cloud.API.Interface` (protocol)
- `Clever.Cloud.Addon` (struct)
- `Clever.Cloud.Addon.ID` (typealias)
- `Clever.Cloud.Addon.Name` (typealias)
- `Clever.Cloud.Application` (struct)
- `Clever.Cloud.Application.Alias` (typealias)
- `Clever.Cloud.Application.ID` (typealias)
- `Clever.Cloud.Deployment` (struct)
- `Clever.Cloud.Deployment.ID` (typealias)
- `Clever.Cloud.Deployment.State` (enum)
- `Clever.Cloud.Failure` (struct)

## Operations

### `Clever.Cloud.API`

- `link(_:in:)`
- `deploy(from:)`
- `address(of:linkedTo:)`
- `locate(_:)`
- `activity(of:)`
