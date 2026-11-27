/* vshx: read a VIctory shader-store entry ("VSH2", see
 * victory/crates/victory-gpu/src/shader_cache.rs encode()) or a bare
 * DXBC container, write the DXBC/DXIL container to <out> (unless "-") and print
 *   <hw-stage> <vkd3d-hash>
 * where vkd3d-hash is vkd3d-proton's vkd3d_shader_hash() (FNV-1 64 over the
 * container), i.e. the name the phone uses for VKD3D_SHADER_DUMP_PATH dumps.
 * build: gcc -O2 -o vshx vshx.c */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>

static const char *stages[8] = { "ls", "hs", "es", "gs", "vs", "ps", "ms", "cs" };

int main(int argc, char **argv)
{
   if (argc < 3) { fprintf(stderr, "usage: vshx entry out|-\n"); return 2; }
   FILE *f = fopen(argv[1], "rb");
   if (!f) { perror(argv[1]); return 2; }
   fseek(f, 0, SEEK_END); long sz = ftell(f); fseek(f, 0, SEEK_SET);
   uint8_t *b = malloc(sz + 1);
   if (fread(b, 1, sz, f) != (size_t)sz) { fprintf(stderr, "read error\n"); return 2; }
   fclose(f);
   const uint8_t *dx = b; size_t n = sz; const char *stage = "-";
   if (sz >= 8 && !memcmp(b, "VSH2", 4)) {
      uint32_t sl, st, dl;
      memcpy(&sl, b + 4, 4);
      if ((size_t)sz < 16 + (size_t)sl) { printf("bad-entry -\n"); return 3; }
      memcpy(&st, b + 8 + sl, 4);
      memcpy(&dl, b + 12 + sl, 4);
      if ((size_t)sz < 16 + (size_t)sl + dl) { printf("bad-entry -\n"); return 3; }
      dx = b + 16 + sl; n = dl;
      stage = st < 8 ? stages[st] : "?";
   }
   if (n < 4 || memcmp(dx, "DXBC", 4)) { printf("%s not-dxbc\n", stage); return 3; }
   uint64_t h = 0xcbf29ce484222325ull;
   for (size_t i = 0; i < n; i++) h = (h * 0x100000001b3ull) ^ dx[i];
   if (strcmp(argv[2], "-")) {
      FILE *o = fopen(argv[2], "wb");
      if (!o || fwrite(dx, 1, n, o) != n) { perror(argv[2]); return 2; }
      fclose(o);
   }
   printf("%s %016llx\n", stage, (unsigned long long)h);
   return 0;
}
