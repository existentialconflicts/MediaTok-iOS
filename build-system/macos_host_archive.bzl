"""Repository rule that downloads the macOS host-architecture archive (arm64 vs x86_64).

In cross-compiled iOS builds (`--ios_multi_cpus=arm64`), BUILD-level `select()` evaluates against the target iOS
configuration (`arm64`) rather than the macOS execution host (`x86_64` on `macos-26-intel` or `arm64` on Apple Silicon).
Selecting the archive inside a repository rule via `rctx.os.arch` guarantees the host-executable toolchain always
matches the machine running Bazel.
"""

def _macos_host_http_archive_impl(rctx):
    arch = rctx.os.arch.lower()
    if arch in ("x86_64", "amd64", "x64"):
        url = rctx.attr.x86_64_url
        sha256 = rctx.attr.x86_64_sha256
        strip_prefix = rctx.attr.x86_64_strip_prefix
    else:
        url = rctx.attr.arm64_url
        sha256 = rctx.attr.arm64_sha256
        strip_prefix = rctx.attr.arm64_strip_prefix

    rctx.download_and_extract(
        url = url,
        sha256 = sha256,
        stripPrefix = strip_prefix,
    )
    if rctx.attr.build_file:
        rctx.file("BUILD.bazel", rctx.read(rctx.attr.build_file))
    elif rctx.attr.build_file_content:
        rctx.file("BUILD.bazel", rctx.attr.build_file_content)
    else:
        fail("macos_host_http_archive requires either build_file or build_file_content")

macos_host_http_archive = repository_rule(
    implementation = _macos_host_http_archive_impl,
    attrs = {
        "arm64_url": attr.string(mandatory = True),
        "arm64_sha256": attr.string(mandatory = True),
        "arm64_strip_prefix": attr.string(default = ""),
        "x86_64_url": attr.string(mandatory = True),
        "x86_64_sha256": attr.string(mandatory = True),
        "x86_64_strip_prefix": attr.string(default = ""),
        "build_file": attr.label(allow_single_file = True),
        "build_file_content": attr.string(default = ""),
    },
)
