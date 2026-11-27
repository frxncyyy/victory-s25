#!/usr/bin/env python3
"""Opcode histogram of a SPIR-V module's function bodies (id-agnostic), for
comparing a locally produced SPIR-V with the phone's dump. usage: spvstat.py a.spv [b.spv]"""
import sys, struct, collections
CF = {248:'Label',249:'Branch',250:'BranchCond',251:'Switch',245:'Phi',246:'LoopMerge',247:'SelectionMerge',
      253:'Return',255:'Unreachable',252:'Kill',5380:'Demote',4416:'TerminateInv'}
def stat(p):
    w = open(p,'rb').read(); n=len(w)//4; w=struct.unpack('<%dI'%n, w[:n*4])
    h=collections.Counter(); i=5; infn=False
    while i<n:
        op=w[i]&0xffff; ln=w[i]>>16 or 1
        if op==54: infn=True
        if infn: h[op]+=1
        if op==56: infn=False
        i+=ln
    return h
a=stat(sys.argv[1])
if len(sys.argv)==2:
    print(' '.join('%s=%d'%(CF[k],a[k]) for k in CF if a[k])); sys.exit(0)
b=stat(sys.argv[2])
cf=' '.join('%s=%d/%d'%(CF[k],a[k],b[k]) for k in CF if a[k] or b[k])
diff=sum(abs(a[k]-b[k]) for k in set(a)|set(b))
cfd=sum(abs(a[k]-b[k]) for k in CF)
print('cfdiff=%d alldiff=%d total=%d/%d %s'%(cfd,diff,sum(a.values()),sum(b.values()),cf))
