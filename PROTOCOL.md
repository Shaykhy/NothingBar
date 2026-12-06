# Nothing ear (1) control protocol

Notes on the Bluetooth protocol NothingBar uses. Values were confirmed against a real Nothing ear (1) (model B181) running firmware `0.6700.1.88`. Other models share the framing but use different value tables.

## Transport

- Bluetooth Classic, **RFCOMM**
- Service UUID `aeac4a03-dff5-498f-843a-34487cf133eb`, found via SDP. The ear (1) advertises it on **channel 15**.
- Only one client can hold the channel at a time.

## Frame format

```
offset  size  field
0       1     0x55           preamble
1       2     control        0x60 0x01 for host → earbuds
3       2     command        little-endian u16 (e.g. 0xC007 → 07 C0)
5       2     payload length little-endian u16
7       1     sequence       1–250, echoed in the reply
8       n     payload
8+n     2     CRC            CRC-16/MODBUS of bytes 0…8+n-1, little-endian
```

**CRC:** CRC-16/MODBUS (reflected polynomial `0xA001`, initial value `0xFFFF`, no final XOR).

**Replies have no CRC.** Frames from the ear (1) carry the same `55 60 01` header but end straight after the payload. Treat the two trailing bytes as a CRC only if they actually match, or you'll swallow the start of the next frame.

The command's high nibble gives its kind: `0xC…` get, `0xF…` set, `0x4…` reply, and `0x7…`/`0xE…` acknowledgement or unsolicited notification.

## Commands (ear (1))

| Feature | Get | Set | Reply / notify | Payload |
|---|---|---|---|---|
| Battery | `C007` | — | `4007`, `E001` | `count, (id, level)…`; id `02` left, `03` right, `04` case; level bit 7 = charging, bits 0–6 = percent |
| Noise control | `C01E` | `F00F` | `401E`, `E003` | set: `01 <mode> 00`; reply: mode at byte 1 |
| EQ preset | `C01F` | `F010` | `401F` | set: `<preset> 00`; reply: preset at byte 0 |
| Low latency | `C041` | `F040` | `4041`, `7040` | set: `01 00` on, `02 00` off; reply: `01` = on |
| Firmware | `C042` | — | `4042` | ASCII version string |
| Find (ring) | — | `F002` | `7002` | `01` start, `00` stop |

### Noise control modes

| Mode | Byte |
|---|---|
| Noise cancellation, high | `01` |
| Noise cancellation, low | `03` |
| Off | `05` |
| Transparency | `07` |

### EQ presets

| Preset | Byte |
|---|---|
| Balanced | `00` |
| Voice | `01` |
| More Treble | `02` |
| More Bass | `03` |

## Example exchange

Battery request and reply (left 90%, right 90%, case not reported while the buds are out):

```
→ 55 60 01 07 c0 00 00 01 ac df
← 55 60 01 07 40 05 00 01 02 02 5a 03 5a
```

Firmware:

```
→ 55 60 01 42 c0 00 00 06 20 d2
← 55 60 01 42 40 0b 00 06 30 2e 36 37 30 30 2e 31 2e 38 38   ("0.6700.1.88")
```

## Sources

- [BudsLink](https://github.com/maniacx/BudsLink): command table and per-model values
- [Creating a Linux controller for the Nothing Ear (2)](https://bharadwaj-raju.github.io/posts/nothing-ear-2-on-linux): framing and packet captures
