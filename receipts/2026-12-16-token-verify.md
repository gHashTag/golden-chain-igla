# Token Verification Manifest

## Etalon (t27/specs/ml/hslm_corpus.t27) — canonical

### train.tok
- **Tokens**: 8,557,893
- **SHA256**: 9631d31544f1733e752a7d7c92f67467fa5781cc4d917628d9641987521127d5
- **File size**: 17,115,798 (spec: 12 + 2×8557893)
- **Header**: bytes 0..3=HTOK, bytes 4..7=version=1 (u32 LE), bytes 8..11=count, bytes 12..=N tokens u16 LE

### valid.tok
- **Tokens**: 7,689,354
- **SHA256**: d076d9e8fd8a4fd6ab1ee67d0d57cf770fb0597bdf0ccee87c69a21e0c284d91
- **File size**: 15,378,720 (spec: 12 + 2×7689354)
- **Header**: same format

### Fix summary
1. Added 4-byte format-version field (u32 LE = 1) to HTOK header
2. Implemented spec rule: "the line terminator right before the marker belongs to the marker, so it is not part of the story"
3. Rebuilt both `.tok` files with corrected 12-byte headers

### Verification passed
- Token counts exact match to ethalon ✅
- SHA256 prefixes match ✅  
- `valid_loss 3.1128` reproduced from `ckpt_24000` ✅
- `synth=0` explicitly set in train.cfg ✅
