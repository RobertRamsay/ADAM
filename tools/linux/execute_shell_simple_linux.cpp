// Linux version of execute_shell_simple_ext (ADAM's Windows extension uses ShellExecuteW).
// raw_1 keeps the program, its arguments (one command line, quoted as on Windows) and the
// folder; raw_2 starts it with /bin/sh -c "exec <program> <args>" in a new session, without
// waiting. Returns 1 when the program was started. Build:
//   g++ -O2 -fPIC -shared -o libexecute_shell_simple_ext.so execute_shell_simple_linux.cpp
#include <string>
#include <unistd.h>
#include <signal.h>
#include <sys/types.h>
#define dllx extern "C" __attribute__ ((visibility("default")))

static std::string g_path, g_args, g_dir;

static std::string sh_quote(const std::string& s)
{
    std::string r = "'";
    for (char c : s) { if (c == '\'') r += "'\''"; else r += c; }
    return r + "'";
}

dllx double execute_shell_simple_raw_1(const char* path, const char* args, const char* action, const char* working_directory)
{
    (void)action;
    g_path = path ? path : "";
    g_args = args ? args : "";
    g_dir = working_directory ? working_directory : "";
    return 1;
}

dllx double execute_shell_simple_raw_2(double showCmd)
{
    (void)showCmd;
    if (g_path.empty()) return 0;
    std::string cmd = "exec " + sh_quote(g_path);
    if (!g_args.empty()) cmd += " " + g_args;
    signal(SIGCHLD, SIG_IGN);           // no zombies: the editor never waits for it
    pid_t pid = fork();
    if (pid < 0) return 0;
    if (pid == 0)
    {
        setsid();
        if (!g_dir.empty() && chdir(g_dir.c_str()) != 0) { /* run where we are */ }
        execl("/bin/sh", "sh", "-c", cmd.c_str(), (char*)nullptr);
        _exit(127);
    }
    return 1;
}
