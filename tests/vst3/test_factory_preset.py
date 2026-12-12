#!/usr/bin/env python3
"""Verify the actual VST3 factory, controller and processor defaults against default.chordpreset."""
import ctypes as C
import math
from pathlib import Path
import struct
import sys
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools'))
from accept_vst3_realtime import (Host, ClassInfo, ParamInfo, method, uid, ok, CALL, P, I, U, D)


def param_id(name):
    value = 2166136261
    for byte in name.encode('ascii'):
        value = ((value ^ byte) * 16777619) & 0xffffffff
    return value


def read_state(component, slot):
    result = bytearray()

    @CALL(I, P, P, I, C.POINTER(I))
    def write(_, source, count, done):
        if count < 0 or len(result) + count > 12 + 54 * 8:
            done[0] = 0
            return 1
        result.extend(C.string_at(source, count))
        done[0] = count
        return 0

    table = (P * 5)(None, None, None, None, C.cast(write, P))
    obj = (P * 1)(C.cast(table, P))
    ok(method(component, slot, I, P)(component, C.cast(obj, P)), 'getState')
    assert len(result) == 12 + 54 * 8
    assert struct.unpack_from('<III', result) == (0x334d4c44, 2, 54)
    return struct.unpack_from('<54d', result, 12)


def main():
    if len(sys.argv) != 2:
        sys.exit('usage: test_factory_preset.py <VST3 module>')
    preset = ET.parse(ROOT / 'presets' / 'default.chordpreset').getroot()
    assert preset.tag == 'CHORDlikeDSP'
    expected = {param_id(p.attrib['id']): (p.attrib['id'], float(p.attrib['value'])) for p in preset}
    assert len(expected) == len(preset) == 54
    host = Host(Path(sys.argv[1]))
    try:
        # Preserve the former VST3 class IDs so existing saved host states remain valid.
        for index, name, cid in (
            (0, b'ACHORD', uid(0xB18E1991, 0x60DD4B25, 0x8D0A66C9, 0xAB94D0A1)),
            (1, b'ACHORD Controller', uid(0xA64335A3, 0x6D2F4C6B, 0xAD6112AA, 0x43108D02)),
        ):
            info = ClassInfo()
            ok(method(host.factory, 5, I, I, P)(host.factory, index, C.byref(info)), 'class info')
            assert info.name == name and host.classes[index] == cid.raw
        class FactoryInfo(C.Structure):
            _fields_ = [('vendor', C.c_char * 64), ('url', C.c_char * 256), ('email', C.c_char * 128), ('flags', I)]
        vendor = FactoryInfo()
        ok(method(host.factory, 3, I, P)(host.factory, C.byref(vendor)), 'factory info')
        assert vendor.vendor == b'Anton Kryzhan'
        assert vendor.url == b'https://github.com/AntonKryzhan/ACHORD'
        assert set(host.ids) == set(expected)
        controller = host.ctrl
        host.comp = host.create(0)
        ok(method(host.comp, 3, I, P)(host.comp, None), 'initialize component')
        processor_state = read_state(host.comp, 13)
        controller_state = read_state(controller, 7)
        for index, identifier in enumerate(host.ids):
            name, plain = expected[identifier]
            info = ParamInfo()
            ok(method(controller, 9, I, I, P)(controller, index, C.byref(info)), 'parameter info')
            current = method(controller, 14, D, U)(controller, identifier)
            assert info.id == identifier
            assert info.default == current == processor_state[index] == controller_state[index], name
            actual = method(controller, 12, D, U, D)(controller, identifier, current)
            assert math.isclose(actual, plain, rel_tol=0.0, abs_tol=1e-10), (name, actual, plain)
        print('PASS: ACHORD identity, original VST3 class IDs, author and all 54 factory/controller/processor default preset values')
    finally:
        host.close()


if __name__ == '__main__':
    main()
