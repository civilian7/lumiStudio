// HashLib4Pascal(465c0c7c2c9a) Include/Simd/Common/HlpSimdProc5Begin_x86_64.inc + Include/Simd/SHA1/SHA1CompressShaNi_x86_64.inc, expanded — MIT, source/system/LICENSE-HashLib4Pascal.txt.
// For Delphi Win64 (MS x64 ABI) only: there are no FPC, SysV or i386 branches.
// Prologue: in addition to the MS x64 ABI argument registers (rcx, rdx, r8, r9), loads the fifth and later arguments from the stack into r10, r11, rax.
asm
  .noframe
  mov r10, [rsp + 40]
// SHA-NI implementation of SHA-1 compress (Intel SHA Extensions). The 20
// sha1rnds4 groups run with the message schedule (sha1msg1/sha1msg2/
// sha1nexte) interleaved. The input is byte-swapped with a single pshufb
// against a full-reverse mask (byte-swap and dword-reverse folded into one
// mask, loaded once into xmm3), so no per-word pshufd is needed. The next
// block's message loads are software-pipelined into rounds 64-79 and the
// data pointer is advanced branchlessly (cmovnz).
// ABI (after HlpSimdProc5Begin_x86_64.inc): rcx = state ptr, rdx = data ptr,
//   r8d = numblocks, r9 = round-constant ptr (unused - sha1rnds4 has the
//   round constants built in), r10 = byte-swap mask ptr (16 bytes; see
//   BSWAP32_MASK, matching OpenSSL K_XX_XX+0xa0).
// Register map (identical to OpenSSL): xmm0 = ABCD state, xmm1 = E,
//   xmm2 = E' (ping-pong), xmm3 = byte-swap mask (loaded once),
//   xmm4-xmm7 = MSG0-MSG3, xmm8 = ABCD_SAVE, xmm9 = E_SAVE.
// Saves: xmm6-xmm15 via the shared HlpSimdNonVolatileSave/Restore include
//   (no-op on SysV); the kernel itself uses only volatile GPRs
//   (rcx/rdx/r8-r11).
// SHA-NI instructions are db-encoded for broad assembler compatibility.
// Encoding notes:
//   sha1rnds4 dst, src, imm = $0F $3A $CC <ModRM> <imm8>
//   sha1nexte dst, src      = $0F $38 $C8 <ModRM>
//   sha1msg1  dst, src      = $0F $38 $C9 <ModRM>
//   sha1msg2  dst, src      = $0F $38 $CA <ModRM>
//   pshufb    dst, src      = $66 $0F $38 $00 <ModRM>
// Reference: OpenSSL CRYPTOGAMS x86_64 sha1_block_data_order_shaext.

// Shared nonvolatile-XMM save (x86-64). Opt-in by inclusion: a kernel that uses
// any of xmm6..xmm15 includes this at its save point (before it first writes
// those registers), and the matching HlpSimdNonVolatileRestore_x86_64.inc at its restore
// point (after the last use, before returning). Light kernels that touch only
// xmm0..xmm5 do NOT include it.
//
// The Microsoft x64 ABI makes xmm6..xmm15 callee-saved (nonvolatile); a kernel
// that clobbers them must preserve them for the caller. All ten are saved with
// one fixed 160-byte frame (a multiple of 16, so it does not disturb a kernel's
// own stack usage). AVX2 kernels only need the low 128 bits preserved (the upper
// halves of ymm are always volatile on Win64), so this 128-bit save covers them
// too. Save with legacy movups is safe: it runs before the first VEX instruction,
// and the matching restore runs after vzeroupper (see the restore include).
//
// On SysV x86-64 (Linux/macOS) xmm6..xmm15 are volatile, so nothing is emitted.
// Save and restore MUST be paired within the same procedure.
  sub       rsp, 160
  movups    [rsp], xmm6
  movups    [rsp + 16], xmm7
  movups    [rsp + 32], xmm8
  movups    [rsp + 48], xmm9
  movups    [rsp + 64], xmm10
  movups    [rsp + 80], xmm11
  movups    [rsp + 96], xmm12
  movups    [rsp + 112], xmm13
  movups    [rsp + 128], xmm14
  movups    [rsp + 144], xmm15

  test r8d, r8d
  jz @sha1ni_done

  // ===== Setup: load state + mask, load & byte-swap first block, offload E =====
  movdqu xmm0, [rcx]
  movd   xmm1, [rcx + $10]
  movdqu xmm3, [r10]           // full-reverse mask (loaded once)

  movdqu xmm4, [rdx]
  pshufd xmm0, xmm0, $1B
  movdqu xmm5, [rdx + $10]
  pshufd xmm1, xmm1, $1B
  movdqu xmm6, [rdx + $20]
  db $66, $0F, $38, $00, $E3      // pshufb xmm4, xmm3
  movdqu xmm7, [rdx + $30]
  db $66, $0F, $38, $00, $EB      // pshufb xmm5, xmm3
  db $66, $0F, $38, $00, $F3      // pshufb xmm6, xmm3
  movdqa xmm9, xmm1
  db $66, $0F, $38, $00, $FB      // pshufb xmm7, xmm3
  jmp    @sha1ni_loop

@sha1ni_loop:
  dec    r8d
  lea    r11, [rdx + $40]
  paddd  xmm1, xmm4
  cmovnz rdx, r11
  movdqa xmm8, xmm0
  db $0F, $38, $C9, $E5           // sha1msg1 xmm4, xmm5
  movdqa xmm2, xmm0
  db $0F, $3A, $CC, $C1, $00      // sha1rnds4 xmm0, xmm1, 0
  db $0F, $38, $C8, $D5           // sha1nexte xmm2, xmm5
  pxor   xmm4, xmm6
  db $0F, $38, $C9, $EE           // sha1msg1 xmm5, xmm6
  db $0F, $38, $CA, $E7           // sha1msg2 xmm4, xmm7

  movdqa xmm1, xmm0
  db $0F, $3A, $CC, $C2, $00      // sha1rnds4 xmm0, xmm2, 0
  db $0F, $38, $C8, $CE           // sha1nexte xmm1, xmm6
  pxor   xmm5, xmm7
  db $0F, $38, $CA, $EC           // sha1msg2 xmm5, xmm4
  db $0F, $38, $C9, $F7           // sha1msg1 xmm6, xmm7
  movdqa xmm2, xmm0
  db $0F, $3A, $CC, $C1, $00      // sha1rnds4 xmm0, xmm1, 0
  db $0F, $38, $C8, $D7           // sha1nexte xmm2, xmm7
  pxor   xmm6, xmm4
  db $0F, $38, $C9, $FC           // sha1msg1 xmm7, xmm4
  db $0F, $38, $CA, $F5           // sha1msg2 xmm6, xmm5

  movdqa xmm1, xmm0
  db $0F, $3A, $CC, $C2, $00      // sha1rnds4 xmm0, xmm2, 0
  db $0F, $38, $C8, $CC           // sha1nexte xmm1, xmm4
  pxor   xmm7, xmm5
  db $0F, $38, $CA, $FE           // sha1msg2 xmm7, xmm6
  db $0F, $38, $C9, $E5           // sha1msg1 xmm4, xmm5
  movdqa xmm2, xmm0
  db $0F, $3A, $CC, $C1, $00      // sha1rnds4 xmm0, xmm1, 0
  db $0F, $38, $C8, $D5           // sha1nexte xmm2, xmm5
  pxor   xmm4, xmm6
  db $0F, $38, $C9, $EE           // sha1msg1 xmm5, xmm6
  db $0F, $38, $CA, $E7           // sha1msg2 xmm4, xmm7

  movdqa xmm1, xmm0
  db $0F, $3A, $CC, $C2, $01      // sha1rnds4 xmm0, xmm2, 1
  db $0F, $38, $C8, $CE           // sha1nexte xmm1, xmm6
  pxor   xmm5, xmm7
  db $0F, $38, $CA, $EC           // sha1msg2 xmm5, xmm4
  db $0F, $38, $C9, $F7           // sha1msg1 xmm6, xmm7
  movdqa xmm2, xmm0
  db $0F, $3A, $CC, $C1, $01      // sha1rnds4 xmm0, xmm1, 1
  db $0F, $38, $C8, $D7           // sha1nexte xmm2, xmm7
  pxor   xmm6, xmm4
  db $0F, $38, $C9, $FC           // sha1msg1 xmm7, xmm4
  db $0F, $38, $CA, $F5           // sha1msg2 xmm6, xmm5

  movdqa xmm1, xmm0
  db $0F, $3A, $CC, $C2, $01      // sha1rnds4 xmm0, xmm2, 1
  db $0F, $38, $C8, $CC           // sha1nexte xmm1, xmm4
  pxor   xmm7, xmm5
  db $0F, $38, $CA, $FE           // sha1msg2 xmm7, xmm6
  db $0F, $38, $C9, $E5           // sha1msg1 xmm4, xmm5
  movdqa xmm2, xmm0
  db $0F, $3A, $CC, $C1, $01      // sha1rnds4 xmm0, xmm1, 1
  db $0F, $38, $C8, $D5           // sha1nexte xmm2, xmm5
  pxor   xmm4, xmm6
  db $0F, $38, $C9, $EE           // sha1msg1 xmm5, xmm6
  db $0F, $38, $CA, $E7           // sha1msg2 xmm4, xmm7

  movdqa xmm1, xmm0
  db $0F, $3A, $CC, $C2, $01      // sha1rnds4 xmm0, xmm2, 1
  db $0F, $38, $C8, $CE           // sha1nexte xmm1, xmm6
  pxor   xmm5, xmm7
  db $0F, $38, $CA, $EC           // sha1msg2 xmm5, xmm4
  db $0F, $38, $C9, $F7           // sha1msg1 xmm6, xmm7
  movdqa xmm2, xmm0
  db $0F, $3A, $CC, $C1, $02      // sha1rnds4 xmm0, xmm1, 2
  db $0F, $38, $C8, $D7           // sha1nexte xmm2, xmm7
  pxor   xmm6, xmm4
  db $0F, $38, $C9, $FC           // sha1msg1 xmm7, xmm4
  db $0F, $38, $CA, $F5           // sha1msg2 xmm6, xmm5

  movdqa xmm1, xmm0
  db $0F, $3A, $CC, $C2, $02      // sha1rnds4 xmm0, xmm2, 2
  db $0F, $38, $C8, $CC           // sha1nexte xmm1, xmm4
  pxor   xmm7, xmm5
  db $0F, $38, $CA, $FE           // sha1msg2 xmm7, xmm6
  db $0F, $38, $C9, $E5           // sha1msg1 xmm4, xmm5
  movdqa xmm2, xmm0
  db $0F, $3A, $CC, $C1, $02      // sha1rnds4 xmm0, xmm1, 2
  db $0F, $38, $C8, $D5           // sha1nexte xmm2, xmm5
  pxor   xmm4, xmm6
  db $0F, $38, $C9, $EE           // sha1msg1 xmm5, xmm6
  db $0F, $38, $CA, $E7           // sha1msg2 xmm4, xmm7

  movdqa xmm1, xmm0
  db $0F, $3A, $CC, $C2, $02      // sha1rnds4 xmm0, xmm2, 2
  db $0F, $38, $C8, $CE           // sha1nexte xmm1, xmm6
  pxor   xmm5, xmm7
  db $0F, $38, $CA, $EC           // sha1msg2 xmm5, xmm4
  db $0F, $38, $C9, $F7           // sha1msg1 xmm6, xmm7
  movdqa xmm2, xmm0
  db $0F, $3A, $CC, $C1, $02      // sha1rnds4 xmm0, xmm1, 2
  db $0F, $38, $C8, $D7           // sha1nexte xmm2, xmm7
  pxor   xmm6, xmm4
  db $0F, $38, $C9, $FC           // sha1msg1 xmm7, xmm4
  db $0F, $38, $CA, $F5           // sha1msg2 xmm6, xmm5

  movdqa xmm1, xmm0
  db $0F, $3A, $CC, $C2, $03      // sha1rnds4 xmm0, xmm2, 3
  db $0F, $38, $C8, $CC           // sha1nexte xmm1, xmm4
  pxor   xmm7, xmm5
  db $0F, $38, $CA, $FE           // sha1msg2 xmm7, xmm6
  movdqu xmm4, [rdx]
  movdqa xmm2, xmm0
  db $0F, $3A, $CC, $C1, $03      // sha1rnds4 xmm0, xmm1, 3
  db $0F, $38, $C8, $D5           // sha1nexte xmm2, xmm5
  movdqu xmm5, [rdx + $10]
  db $66, $0F, $38, $00, $E3      // pshufb xmm4, xmm3

  movdqa xmm1, xmm0
  db $0F, $3A, $CC, $C2, $03      // sha1rnds4 xmm0, xmm2, 3
  db $0F, $38, $C8, $CE           // sha1nexte xmm1, xmm6
  movdqu xmm6, [rdx + $20]
  db $66, $0F, $38, $00, $EB      // pshufb xmm5, xmm3

  movdqa xmm2, xmm0
  db $0F, $3A, $CC, $C1, $03      // sha1rnds4 xmm0, xmm1, 3
  db $0F, $38, $C8, $D7           // sha1nexte xmm2, xmm7
  movdqu xmm7, [rdx + $30]
  db $66, $0F, $38, $00, $F3      // pshufb xmm6, xmm3

  movdqa xmm1, xmm0
  db $0F, $3A, $CC, $C2, $03      // sha1rnds4 xmm0, xmm2, 3
  db $41, $0F, $38, $C8, $C9      // sha1nexte xmm1, xmm9
  db $66, $0F, $38, $00, $FB      // pshufb xmm7, xmm3

  paddd  xmm0, xmm8
  movdqa xmm9, xmm1

  jnz    @sha1ni_loop

  pshufd xmm0, xmm0, $1B
  pshufd xmm1, xmm1, $1B
  movdqu [rcx], xmm0
  movd   [rcx + $10], xmm1

@sha1ni_done:

// Shared nonvolatile-XMM restore (x86-64). Mirror of HlpSimdNonVolatileSave_x86_64.inc:
// restores xmm6..xmm15 and frees the 160-byte save frame. Include it at the
// kernel's restore point (after the last use of xmm6..15, and after any vzeroupper,
// before returning), in any procedure that included HlpSimdNonVolatileSave_x86_64.inc.
// Legacy movups here is safe because a ymm kernel has already issued vzeroupper,
// and a VEX-128-only kernel leaves the upper halves clean. No-op on SysV x86-64.
  movups    xmm6, [rsp]
  movups    xmm7, [rsp + 16]
  movups    xmm8, [rsp + 32]
  movups    xmm9, [rsp + 48]
  movups    xmm10, [rsp + 64]
  movups    xmm11, [rsp + 80]
  movups    xmm12, [rsp + 96]
  movups    xmm13, [rsp + 112]
  movups    xmm14, [rsp + 128]
  movups    xmm15, [rsp + 144]
  add       rsp, 160
