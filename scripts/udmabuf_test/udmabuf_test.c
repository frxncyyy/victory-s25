/* Probe: memfd (sealed) -> udmabuf dma-buf -> KGSL DMABUF import, and also KGSL ADDR import of an
 * anonymous and of a memfd-backed shared mapping. Prints errno of each step. */
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <sys/syscall.h>
#include <unistd.h>
#include <linux/udmabuf.h>
#include "msm_kgsl.h"

static int kgsl_import(int kfd, int type, void *priv, size_t priv_len, uint64_t flags) {
    struct kgsl_gpuobj_import req = { .priv = (uintptr_t)priv, .priv_len = priv_len, .flags = flags, .type = type };
    int r = ioctl(kfd, IOCTL_KGSL_GPUOBJ_IMPORT, &req);
    if (r) return -errno;
    struct kgsl_gpumem_free_id f = { .id = req.id }; ioctl(kfd, IOCTL_KGSL_GPUMEM_FREE_ID, &f);
    return (int)req.id;
}

int main(void) {
    const size_t sz = 4 << 20;
    int kfd = open("/dev/kgsl-3d0", O_RDWR | O_CLOEXEC);
    printf("kgsl open: %d (%s)\n", kfd, kfd < 0 ? strerror(errno) : "ok");
    void *anon = mmap(NULL, sz, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    memset(anon, 1, sz);
    struct kgsl_gpuobj_import_useraddr ua = { .virtaddr = (uintptr_t)anon };
    printf("ADDR import anon rw: %d\n", kgsl_import(kfd, KGSL_USER_MEM_TYPE_ADDR, &ua, sz, 0));

    int mfd = syscall(SYS_memfd_create, "probe", MFD_ALLOW_SEALING | MFD_CLOEXEC);
    printf("memfd: %d\n", mfd);
    printf("ftruncate: %d\n", ftruncate(mfd, sz));
    printf("seal shrink: %d (%s)\n", fcntl(mfd, F_ADD_SEALS, F_SEAL_SHRINK), strerror(errno));
    void *sh = mmap(NULL, sz, PROT_READ | PROT_WRITE, MAP_SHARED, mfd, 0);
    memset(sh, 2, sz);
    struct kgsl_gpuobj_import_useraddr us = { .virtaddr = (uintptr_t)sh };
    printf("ADDR import memfd shared: %d\n", kgsl_import(kfd, KGSL_USER_MEM_TYPE_ADDR, &us, sz, 0));

    int u = open("/dev/udmabuf", O_RDWR | O_CLOEXEC);
    printf("udmabuf open: %d (%s)\n", u, u < 0 ? strerror(errno) : "ok");
    if (u >= 0) {
        struct udmabuf_create c = { .memfd = mfd, .flags = UDMABUF_FLAGS_CLOEXEC, .offset = 0, .size = sz };
        int dfd = ioctl(u, UDMABUF_CREATE, &c);
        printf("udmabuf create: %d (%s)\n", dfd, dfd < 0 ? strerror(errno) : "ok");
        if (dfd >= 0) {
            struct kgsl_gpuobj_import_dma_buf db = { .fd = dfd };
            printf("DMABUF import: %d\n", kgsl_import(kfd, KGSL_USER_MEM_TYPE_DMABUF, &db, sizeof db, 0));
        }
    }
    return 0;
}
