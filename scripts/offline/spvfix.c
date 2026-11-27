/* Same post-pass as vkd3d-proton victory-s25 dxil.c (commit ce0e565):
 * terminate every open SPIR-V block with OpUnreachable.
 * usage: spvfix in.spv out.spv   (prints number of fixes on stderr) */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <stdbool.h>
static bool term(uint32_t op){switch(op){case 249:case 250:case 251:case 252:case 253:case 254:case 255:
case 4416:case 4448:case 4449:case 5294:return true;default:return false;}}
int main(int argc,char**argv){
  if(argc<3){fprintf(stderr,"usage: spvfix in out\n");return 2;}
  FILE*f=fopen(argv[1],"rb"); if(!f){perror(argv[1]);return 2;}
  fseek(f,0,SEEK_END); long sz=ftell(f); fseek(f,0,SEEK_SET);
  uint32_t*in=malloc(sz+4); if(fread(in,1,sz,f)!=(size_t)sz){return 2;} fclose(f);
  size_t count=sz/4,i,fixes=0,oc=5; bool ib=false;
  uint32_t*out=malloc((count*2+8)*4);
  if(count<5){fwrite(in,1,sz,fopen(argv[2],"wb"));return 0;}
  memcpy(out,in,20);
  for(i=5;i<count;){uint32_t op=in[i]&0xffff,len=in[i]>>16; if(!len||i+len>count)len=count-i;
    if(ib&&(op==248||op==56)){out[oc++]=(1u<<16)|255u;fixes++;}
    if(op==248)ib=true; else if(op==56||term(op))ib=false;
    memcpy(out+oc,in+i,len*4); oc+=len; i+=len;}
  FILE*o=fopen(argv[2],"wb"); fwrite(out,4,oc,o); fclose(o);
  fprintf(stderr,"spvfix: %zu\n",fixes); return 0;}
