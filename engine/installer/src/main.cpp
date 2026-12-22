#include <iostream>
#include <span>
#include <string>
#include <string_view>

#include "installer_ops.h"
#include "version.h"

namespace {

void print_banner() {
    std::cout << "============================================================\n"
              << "  The Great War V2 -- Native Component Installer v" << tgwv2_inst::kInstVerString << "\n"
              << "============================================================\n";
}

void print_usage() {
    print_banner();
    std::cout << "\nUsage:\n"
              << "  TGWV2-Setup.exe [install | uninstall | status] [options]\n\n"
              << "Commands:\n"
              << "  install                 Verify game build and install V2 native DLLs\n"
              << "  uninstall               Remove V2 files and restore game folder byte-for-byte\n"
              << "  status                  Check game build, Workshop mod, and V2 install state\n"
              << "  (no arguments)          Open simple interactive menu\n\n"
              << "Options:\n"
              << "  --game-dir <path>       Explicit path to TheGreatWar folder\n"
              << "  --steam-root <path>     Explicit Steam root folder (for testing/portable Steam)\n"
              << "  --payload-dir <path>    Path to payload directory (default: ./payload)\n"
              << "  --workshop-dir <path>   Explicit Workshop mod folder to check version\n"
              << "  --build-spec <path>     Path to target build settings file (default: target_build.spec)\n"
              << "  --force                 Override external modification guard on upgrade/remove\n"
              << "  --version               Print installer version and exit\n"
              << "  --help, -h              Print this help and exit\n";
}

int run_interactive(const tgwv2_inst::InstallerOptions& opts, const char* argv0) {
    print_banner();
    std::cout << "\nChecking current status...\n\n";
    (void)tgwv2_inst::run_status(opts, argv0);

    std::cout << "\nChoose an action:\n"
              << "  [1] Install Great War V2 native component\n"
              << "  [2] Uninstall Great War V2 (restore stock folder)\n"
              << "  [3] Re-check status\n"
              << "  [Q] Quit\n"
              << "\nEnter choice: ";
    std::string line;
    if (!std::getline(std::cin, line) || line.empty()) {
        return tgwv2_inst::exit_code::kOk;
    }

    tgwv2_inst::OpResult res;
    if (line == "1") {
        res = tgwv2_inst::run_install(opts, argv0);
    } else if (line == "2") {
        res = tgwv2_inst::run_uninstall(opts, argv0);
    } else if (line == "3") {
        res = tgwv2_inst::run_status(opts, argv0);
    } else {
        std::cout << "No changes made.\n";
        return tgwv2_inst::exit_code::kOk;
    }

    std::cout << "\nPress Enter to close...";
    std::string pause;
    (void)std::getline(std::cin, pause);
    return res.code;
}

struct ParsedCli {
    tgwv2_inst::InstallerOptions opts;
    std::string command;
    bool exit_early = false;
    int exit_code_val = tgwv2_inst::exit_code::kOk;
};

std::string* match_value_flag(std::string_view arg, tgwv2_inst::InstallerOptions& opts) {
    if (arg == "--game-dir") {
        return &opts.game_dir;
    }
    if (arg == "--steam-root") {
        return &opts.steam_root;
    }
    if (arg == "--payload-dir") {
        return &opts.payload_dir;
    }
    if (arg == "--workshop-dir") {
        return &opts.workshop_dir;
    }
    if (arg == "--build-spec") {
        return &opts.build_spec_path;
    }
    return nullptr;
}

bool apply_cli_arg(std::span<char*> args, std::size_t& idx, ParsedCli& cli) {
    const std::string_view arg(args[idx]);
    if (arg == "--help" || arg == "-h") {
        print_usage();
        cli.exit_early = true;
        return false;
    }
    if (arg == "--version") {
        std::cout << "TGWV2-Setup " << tgwv2_inst::kInstVerString << "\n";
        cli.exit_early = true;
        return false;
    }
    if (std::string* target = match_value_flag(arg, cli.opts); target != nullptr) {
        if (idx + 1 >= args.size()) {
            std::cerr << "Missing value for " << arg << "\n";
            cli.exit_early = true;
            cli.exit_code_val = tgwv2_inst::exit_code::kUsageOrError;
            return false;
        }
        *target = args[++idx];
        return true;
    }
    if (arg == "--force") {
        cli.opts.force = true;
        return true;
    }
    if (arg == "--verbose") {
        cli.opts.verbose = true;
        return true;
    }
    if (cli.command.empty() && (arg == "install" || arg == "uninstall" || arg == "status")) {
        cli.command = std::string(arg);
        return true;
    }
    std::cerr << "Unknown argument: " << arg << "\n";
    print_usage();
    cli.exit_early = true;
    cli.exit_code_val = tgwv2_inst::exit_code::kUsageOrError;
    return false;
}

ParsedCli parse_cli(std::span<char*> args) {
    ParsedCli cli;
    for (std::size_t idx = 1; idx < args.size(); ++idx) {
        if (!apply_cli_arg(args, idx, cli)) {
            return cli;
        }
    }
    return cli;
}

int dispatch_cli(std::span<char*> args) {
    const ParsedCli cli = parse_cli(args);
    if (cli.exit_early) {
        return cli.exit_code_val;
    }
    const char* argv0 = !args.empty() ? args[0] : "";
    if (cli.command.empty()) {
        return run_interactive(cli.opts, argv0);
    }
    if (cli.command == "status") {
        return tgwv2_inst::run_status(cli.opts, argv0).code;
    }
    if (cli.command == "install") {
        return tgwv2_inst::run_install(cli.opts, argv0).code;
    }
    return tgwv2_inst::run_uninstall(cli.opts, argv0).code;
}

} // namespace

int main(int argc, char* argv[]) {
    try {
        const std::size_t count = argc > 0 ? static_cast<std::size_t>(argc) : 0U;
        return dispatch_cli(std::span<char*>(argv, count));
    } catch (const std::exception& ex) {
        std::cerr << "ERROR: unexpected failure: " << ex.what() << "\n";
        return tgwv2_inst::exit_code::kUsageOrError;
    } catch (...) {
        std::cerr << "ERROR: unexpected unknown failure\n";
        return tgwv2_inst::exit_code::kUsageOrError;
    }
}
