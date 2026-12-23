// Prints a line each time the file at argv[1] is written or replaced.
// Exits when the process that started it does.

#include <fcntl.h>
#include <stdio.h>
#include <sys/event.h>
#include <unistd.h>

// macOS saves preferences by replacing the file, so a watch ends with the old copy
static int watch(int kq, const char *path) {
    int fd;
    while ((fd = open(path, O_EVTONLY | O_CLOEXEC)) < 0) {
        if (getppid() == 1) return -1;
        usleep(100000);
    }
    struct kevent change;
    EV_SET(&change, fd, EVFILT_VNODE, EV_ADD | EV_CLEAR,
           NOTE_WRITE | NOTE_DELETE | NOTE_RENAME, 0, NULL);
    if (kevent(kq, &change, 1, NULL, 0, NULL) < 0) {
        perror("kevent");
        return -1;
    }
    return fd;
}

int main(int argc, char **argv) {
    if (argc != 2) {
        fprintf(stderr, "usage: watch_file PATH\n");
        return 2;
    }

    int kq = kqueue();
    struct kevent event;
    EV_SET(&event, getppid(), EVFILT_PROC, EV_ADD, NOTE_EXIT, 0, NULL);
    if (kq < 0 || getppid() == 1 || kevent(kq, &event, 1, NULL, 0, NULL) < 0) return 1;

    int fd = watch(kq, argv[1]);
    while (fd >= 0 && kevent(kq, NULL, 0, &event, 1, NULL) > 0) {
        if (event.filter == EVFILT_PROC) return 0;
        if (event.fflags & (NOTE_DELETE | NOTE_RENAME)) {
            close(fd);
            fd = watch(kq, argv[1]);
        }
        // Printed once the new copy is watched, so no write in between is missed
        if (puts("changed") == EOF || fflush(stdout) == EOF) return 1;
    }
    return 1;
}
