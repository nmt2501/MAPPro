#!/usr/bin/env python3
"""inject_lc.py — thêm LC_LOAD_DYLIB vào Mach-O (arm64) mà không cần insert_dylib.

Chỉ hoạt động khi binary có "header pad" đủ chỗ (Unity/Unreal build thường có).
Kiểm tra xong mới ghi; nếu không đủ chỗ sẽ thoát với mã 2 để script gọi insert_dylib.

    python3 inject_lc.py <binary> <dylib_path_in_bundle> [--check]
"""
import struct
import sys

LC_LOAD_DYLIB = 0x0C
LC_SEGMENT_64 = 0x19
LC_CODE_SIGNATURE = 0x1D
LC_ENCRYPTION_INFO_64 = 0x2C


class MachOError(Exception):
    pass


def parse_load_commands(data):
    if len(data) < 32:
        raise MachOError("file quá nhỏ")
    magic = struct.unpack_from("<I", data, 0)[0]
    if magic not in (0xFEEDFACF,):
        raise MachOError("không phải Mach-O 64-bit little-endian (magic=%08X)" % magic)

    ncmds, sizeofcmds = struct.unpack_from("<II", data, 16)
    header_end = 32 + sizeofcmds
    if header_end > len(data):
        raise MachOError("sizeofcmds vượt quá kích thước file")

    cmds = []
    off = 32
    for _ in range(ncmds):
        if off + 8 > header_end:
            raise MachOError("load command vượt vùng sizeofcmds")
        cmd, cmdsize = struct.unpack_from("<II", data, off)
        if cmdsize < 8 or off + cmdsize > header_end:
            raise MachOError("cmdsize không hợp lệ tại offset %d" % off)
        cmds.append((cmd, cmdsize, off))
        off += cmdsize

    if off != header_end:
        raise MachOError("tổng cmdsize không khớp sizeofcmds (%d != %d)" % (off, header_end))

    return magic, ncmds, sizeofcmds, header_end, cmds


def text_padding(data, header_end, cmds):
    """Khoảng trống giữa cuối load command và byte đầu tiên có dữ liệu trong file."""
    candidates = []
    for cmd, cmdsize, off in cmds:
        if cmd != LC_SEGMENT_64:
            continue
        body = off + 8
        fileoff, filesize = struct.unpack_from("<QQ", data, body + 32)
        nsects = struct.unpack_from("<I", data, body + 56)[0]
        for j in range(nsects):
            so = body + 64 + j * 80
            sect_size = struct.unpack_from("<Q", data, so + 40)[0]
            sect_off = struct.unpack_from("<I", data, so + 48)[0]
            if sect_off:
                candidates.append(sect_off)
        # segment có fileoff > 0 cũng giới hạn vùng ghi
        if fileoff:
            candidates.append(fileoff)
    if not candidates:
        raise MachOError("không tìm được mốc dữ liệu đầu tiên")
    first = min(candidates)
    return first - header_end, first


def build_dylib_command(path):
    name = path.encode("utf-8") + b"\0"
    cmdsize = 24 + len(name)
    cmdsize = (cmdsize + 7) & ~7  # căn 8 byte
    raw = struct.pack("<IIIIII", LC_LOAD_DYLIB, cmdsize, 24, 2, 0x10000, 0x10000)
    raw += name
    raw += b"\0" * (cmdsize - len(raw))
    assert len(raw) == cmdsize
    return raw


def inject(binary, dylib_path, check_only=False):
    with open(binary, "rb") as fh:
        data = bytearray(fh.read())

    magic, ncmds, sizeofcmds, header_end, cmds = parse_load_commands(data)

    for cmd, _, off in cmds:
        if cmd == LC_ENCRYPTION_INFO_64:
            cryptid = struct.unpack_from("<I", data, off + 8 + 12)[0]
            if cryptid != 0:
                print("  ! binary còn mã hoá App Store (cryptid=%d) — dùng IPA đã giải mã" % cryptid)
                return 3

    for cmd, _, off in cmds:
        if cmd == LC_LOAD_DYLIB:
            name_off = struct.unpack_from("<I", data, off + 8)[0]
            end = data.index(b"\0", off + name_off)
            if data[off + name_off:end].decode("utf-8", "ignore") == dylib_path:
                print("  = đã có LC_LOAD_DYLIB %s, bỏ qua" % dylib_path)
                return 0

    new_cmd = build_dylib_command(dylib_path)
    padding, first_data = text_padding(data, header_end, cmds)
    print("  header_end=%d first_data=%d padding=%d cần=%d" %
          (header_end, first_data, padding, len(new_cmd)))

    if padding < len(new_cmd):
        print("  ! không đủ header pad (%d < %d)" % (padding, len(new_cmd)))
        return 2
    if check_only:
        return 0

    data[header_end:header_end + padding] = b"\0" * padding
    data[header_end:header_end + len(new_cmd)] = new_cmd
    struct.pack_into("<II", data, 16, ncmds + 1, sizeofcmds + len(new_cmd))

    with open(binary, "wb") as fh:
        fh.write(data)

    # đọc lại để chắc chắn
    with open(binary, "rb") as fh:
        verify = fh.read()
    _, n2, s2, _, cmds2 = parse_load_commands(verify)
    found = False
    for cmd, _, off in cmds2:
        if cmd == LC_LOAD_DYLIB:
            name_off = struct.unpack_from("<I", verify, off + 8)[0]
            end = verify.index(b"\0", off + name_off)
            if verify[off + name_off:end].decode("utf-8", "ignore") == dylib_path:
                found = True
    if not found:
        raise MachOError("ghi xong nhưng đọc lại không thấy load command")
    print("  + đã thêm LC_LOAD_DYLIB, ncmds %d -> %d" % (ncmds, n2))
    return 0


def main():
    if len(sys.argv) < 3:
        print(__doc__)
        return 1
    binary, dylib_path = sys.argv[1], sys.argv[2]
    check_only = "--check" in sys.argv[3:]
    try:
        return inject(binary, dylib_path, check_only)
    except MachOError as e:
        print("  ! lỗi Mach-O: %s" % e)
        return 2


if __name__ == "__main__":
    sys.exit(main())