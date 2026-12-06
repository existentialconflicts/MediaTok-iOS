load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")

# Owner: MediaTok. Independent Bazel module for Waves 26-28 (Userbot, AdminLog, Session Defense,
# MediaTok Pro, Finance, Multi-Wallets Gram/CryptoBot/xRocket) and the Feature Showcase UI.
# Extracted from MTAppearance so edits to PowerSuite do not rebuild the 51K-LOC Appearance target.

swift_library(
    name = "MTPowerSuite",
    module_name = "MTPowerSuite",
    srcs = glob([
        "Sources/**/*.swift",
    ]),
    copts = [
        "-warnings-as-errors",
    ],
    deps = [
        "//MediaTok/MTCore:MTCore",
        "//MediaTok/MTHooks:MTHooks",
        "//MediaTok/MTSettingsUI:MTSettingsUI",
        "//MediaTok/Features/Shared:MTFeaturesShared",
        "//MediaTok/Features/Appearance:MTAppearanceSettings",
        "//MediaTok/Features/Appearance:MTAppearance",
        "//submodules/SSignalKit/SwiftSignalKit:SwiftSignalKit",
        "//submodules/Postbox:Postbox",
        "//submodules/TelegramCore:TelegramCore",
        "//submodules/AccountContext:AccountContext",
        "//submodules/TelegramPresentationData:TelegramPresentationData",
        "//submodules/TelegramStringFormatting:TelegramStringFormatting",
        "//submodules/Display:Display",
        "//submodules/AsyncDisplayKit:AsyncDisplayKit",
        "//submodules/ItemListUI:ItemListUI",
        "//submodules/ContextUI:ContextUI",
        "//submodules/ImageCompression:ImageCompression",
    ],
    visibility = [
        "//visibility:public",
    ],
)
