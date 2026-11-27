/* lmkprot: tell lmkd (over its control socket) that the given pids have a low oom_adj, so lmkd picks other
 * victims first. lmkd keeps running (stopping it deadlocks ActivityManager). Root only (socket is system:system 0660).
 * Usage: lmkprot <uid> <oom_adj> [interval_s=2] [max_s=1800] : re-sends LMK_PROCPRIO for every process of <uid>
 * every interval (AMS may resend its own value for the main process). Revert: stop it; AMS resends adj on the next change. */
#include <dirent.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/un.h>
#include <unistd.h>
#include <arpa/inet.h>

#define LMK_PROCPRIO 1

static int connect_lmkd(void) {
    int s = socket(AF_UNIX, SOCK_SEQPACKET | SOCK_CLOEXEC, 0);
    struct sockaddr_un a = {0};
    a.sun_family = AF_UNIX;
    strcpy(a.sun_path, "/dev/socket/lmkd");
    if (s < 0 || connect(s, (struct sockaddr *)&a, sizeof(a)) < 0) { perror("connect lmkd"); return -1; }
    return s;
}

int main(int argc, char **argv) {
    if (argc < 3) { fprintf(stderr, "usage: %s uid oom_adj [interval] [max]\n", argv[0]); return 2; }
    int uid = atoi(argv[1]), adj = atoi(argv[2]);
    int iv = argc > 3 ? atoi(argv[3]) : 2, max = argc > 4 ? atoi(argv[4]) : 1800;
    int s = connect_lmkd();
    if (s < 0) return 1;
    for (int t = 0; t <= max; t += iv) {
        DIR *d = opendir("/proc");
        struct dirent *e;
        int n = 0;
        while (d && (e = readdir(d))) {
            int pid = atoi(e->d_name);
            if (pid <= 0) continue;
            char p[64]; struct stat st;
            snprintf(p, sizeof p, "/proc/%d", pid);
            if (stat(p, &st) || (int)st.st_uid != uid) continue;
            /* lmkd reads every field in network byte order */
            int pkt[5] = { (int)htonl(LMK_PROCPRIO), (int)htonl(pid), (int)htonl(uid), (int)htonl(adj), (int)htonl(0) /* PROC_TYPE_APP */ };
            if (send(s, pkt, sizeof pkt, 0) < 0) { close(s); s = connect_lmkd(); if (s < 0) return 1; }
            n++;
        }
        if (d) closedir(d);
        if (t == 0) printf("lmkprot: %d processes of uid %d -> adj %d\n", n, uid, adj), fflush(stdout);
        sleep(iv);
    }
    return 0;
}
