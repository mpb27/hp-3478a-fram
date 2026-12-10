if ($env.OSS_CAD_SUITE_ACTIVE? | is-empty) {
    $env.OSS_CAD_SUITE_ACTIVE = true

    # Find root dir
    if ($env.YOSYSHQ_ROOT? | is-empty) {
        $env.YOSYSHQ_ROOT = $env.FILE_PWD
    }

    # Prefix right prompt
    let base_right_prompt = $env.PROMPT_COMMAND_RIGHT?
    $env.PROMPT_COMMAND_RIGHT = {||
        let rest = match ($base_right_prompt | describe) {
            "closure" => (do $base_right_prompt)
            "nothing" => ""
            _ => ($base_right_prompt | into string)
        }
        if ($rest | is-empty) {
            "[OSS CAD Suite]"
        } else {
            $"[OSS CAD Suite] ($rest)"
        }
    }

    # Set environment variables
    $env.SSL_CERT_FILE = ($env.YOSYSHQ_ROOT | path join "etc" "cacert.pem")
    $env.PATH = ($env.PATH | prepend [
        ($env.YOSYSHQ_ROOT | path join "bin")
        ($env.YOSYSHQ_ROOT | path join "lib")
    ])
    $env.PYTHON_EXECUTABLE = ($env.YOSYSHQ_ROOT | path join "lib" "python3.exe")
    $env.QT_PLUGIN_PATH = ($env.YOSYSHQ_ROOT | path join "lib" "qt6" "plugins")
    $env.QT_LOGGING_RULES = "*=false"
    $env.GTK_EXE_PREFIX = $env.YOSYSHQ_ROOT
    $env.GTK_DATA_PREFIX = $env.YOSYSHQ_ROOT
    $env.GDK_PIXBUF_MODULEDIR = ($env.YOSYSHQ_ROOT | path join "lib" "gdk-pixbuf-2.0" "2.10.0" "loaders")
    $env.GDK_PIXBUF_MODULE_FILE = ($env.YOSYSHQ_ROOT | path join "lib" "gdk-pixbuf-2.0" "2.10.0" "loaders.cache")

    # Update GDK pixbuf loaders cache
    ^($env.YOSYSHQ_ROOT | path join "lib" "gdk-pixbuf-query-loaders.exe") --update-cache

    # Additional environment variable
    $env.OPENFPGALOADER_SOJ_DIR = ($env.YOSYSHQ_ROOT | path join "share" "openFPGALoader")
}