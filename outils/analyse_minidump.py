# Analyse d un minidump Windows de Godot/Hollowrim : exception, fil fautif (nom), modules, adresses de module trouvees dans la pile.
# usage : python3 -I outils/analyse_minidump.py <fichier.dmp>   (dumps : %LOCALAPPDATA%\CrashDumps). Sans symboles : adresses en module+offset.
import struct, sys
def rd(f, off, fmt):
    f.seek(off); n = struct.calcsize(fmt); return struct.unpack(fmt, f.read(n))
def u16str(f, rva):
    f.seek(rva); n = struct.unpack('<I', f.read(4))[0]; return f.read(n).decode('utf-16le', 'replace')
def main(p):
    f = open(p, 'rb')
    sig, ver, nstreams, dirrva, chk, ts, flags = rd(f, 0, '<IIIIIIQ')
    assert sig == 0x504d444d, 'not a minidump'
    streams = {}
    for i in range(nstreams):
        t, size, rva = rd(f, dirrva + 12 * i, '<III')
        streams.setdefault(t, []).append((size, rva))
    # modules
    mods = []
    if 4 in streams:
        size, rva = streams[4][0]
        n = rd(f, rva, '<I')[0]
        for i in range(n):
            base, msize, cks, tds, nrva = rd(f, rva + 4 + i * 108, '<QIIII')
            mods.append((base, msize, u16str(f, nrva)))
    def modof(a):
        for b, s, n in mods:
            if b <= a < b + s: return '%s+0x%x' % (n.split('\\')[-1], a - b)
        return hex(a)
    # exception
    exc = None
    if 6 in streams:
        size, rva = streams[6][0]
        tid, _ = rd(f, rva, '<II')
        code, fl, rec, addr, npar = rd(f, rva + 8, '<IIQQI')
        params = rd(f, rva + 8 + 4 + 4 + 8 + 8 + 4 + 4, '<15Q')
        exc = (tid, code, addr, params[:npar])
        print('EXCEPTION thread=%d code=0x%x addr=%s params=%s' % (tid, code, modof(addr), [hex(x) for x in params[:npar]]))
    # thread names
    names = {}
    if 24 in streams:
        size, rva = streams[24][0]
        n = rd(f, rva, '<I')[0]
        for i in range(n):
            tid, _, nrva = rd(f, rva + 4 + i * 12, '<IQ')[0], 0, rd(f, rva + 4 + i * 12 + 4, '<Q')[0]
            names[tid] = u16str(f, nrva)
    # threads
    threads = {}
    if 3 in streams:
        size, rva = streams[3][0]
        n = rd(f, rva, '<I')[0]
        for i in range(n):
            tid, susp, prio, prio_class, teb, stack_start, stack_size, stack_rva, ctx_size, ctx_rva = rd(f, rva + 4 + i * 48, '<IIIIQQIIII')
            threads[tid] = (stack_start, stack_size, stack_rva, ctx_rva)
    print('threads: %d' % len(threads))
    for tid in threads:
        print('  tid %d name=%s' % (tid, names.get(tid, '?')))
    return f, streams, mods, modof, exc, threads, names
if __name__ == '__main__':
    f, streams, mods, modof, exc, threads, names = main(sys.argv[1])
    print('modules:')
    for b, s, n in mods:
        if any(k in n.lower() for k in ('igvk', 'hollowrim', 'godot', 'vulkan', 'igd', 'ig9', 'nvoglv', 'atio', 'amdvlk', 'd3d12', 'opengl')):
            print('  %x %s' % (b, n))
    if exc:
        tid = exc[0]
        ss, sz, srva, crva = threads[tid]
        # contexte x64 : RIP à +0xF8, RSP à +0x98
        f.seek(crva + 0x98); rsp = struct.unpack('<Q', f.read(8))[0]
        print('crashing thread name=%s rsp=%x stack=[%x..%x]' % (names.get(tid, '?'), rsp, ss, ss + sz))
        f.seek(srva); data = f.read(sz)
        # remonte la pile : adresses de retour plausibles (dans un module) à partir de rsp
        off = max(rsp - ss, 0)
        out = []
        for i in range(off, min(off + 0x4000, len(data) - 8), 8):
            v = struct.unpack_from('<Q', data, i)[0]
            m = modof(v)
            if '+0x' in m:
                out.append(m)
        print('pile (adresses de module trouvées depuis rsp, 60 premières) :')
        for m in out[:60]:
            print('   ', m)
