"""Box-downsample a Radiance .hdr by 2x (IBL only needs low frequencies).
Usage: python3 scripts/assets/hdr_downsample.py public/assets/env/<src_512.hdr> public/assets/env/meadow_256.hdr"""
import sys
import numpy as np

def read_hdr(path):
    data = open(path, 'rb').read()
    head_end = data.index(b'\n\n') + 2
    res_end = data.index(b'\n', head_end)
    parts = data[head_end:res_end].split()
    h, w = int(parts[1]), int(parts[3])
    pos, out = res_end + 1, np.zeros((h, w, 4), np.uint8)
    for y in range(h):
        if data[pos] == 2 and data[pos + 1] == 2:  # new-style RLE scanline
            pos += 4
            for c in range(4):
                x = 0
                while x < w:
                    n = data[pos]; pos += 1
                    if n > 128:
                        n -= 128; out[y, x:x + n, c] = data[pos]; pos += 1
                    else:
                        out[y, x:x + n, c] = np.frombuffer(data[pos:pos + n], np.uint8); pos += n
                    x += n
        else:
            out[y] = np.frombuffer(data[pos:pos + w * 4], np.uint8).reshape(w, 4); pos += w * 4
    e = out[..., 3].astype(np.float32)
    f = np.where(out[..., 3] > 0, np.ldexp(1.0, (e - 136).astype(np.int32)), 0)
    return out[..., :3].astype(np.float32) * f[..., None]

def write_hdr(path, rgb):
    h, w, _ = rgb.shape
    m = rgb.max(axis=2)
    mant, ex = np.frexp(m)
    scale = np.where(m > 1e-32, mant * 256.0 / np.maximum(m, 1e-32), 0)
    rgbe = np.zeros((h, w, 4), np.uint8)
    rgbe[..., :3] = np.clip(rgb * scale[..., None], 0, 255).astype(np.uint8)
    rgbe[..., 3] = np.where(m > 1e-32, ex + 128, 0).astype(np.uint8)
    with open(path, 'wb') as f:
        f.write(b'#?RADIANCE\nFORMAT=32-bit_rle_rgbe\n\n' + f'-Y {h} +X {w}\n'.encode())
        f.write(rgbe.tobytes())  # flat (non-RLE) scanlines are valid for widths < 8 or when unflagged

src = read_hdr(sys.argv[1])
h, w = src.shape[0] // 2 * 2, src.shape[1] // 2 * 2
small = src[:h, :w].reshape(h // 2, 2, w // 2, 2, 3).mean(axis=(1, 3))
write_hdr(sys.argv[2], small)
print(sys.argv[2], small.shape, 'mean', small.mean(axis=(0, 1)).round(3), 'src mean', src.mean(axis=(0, 1)).round(3))
