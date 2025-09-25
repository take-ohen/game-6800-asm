;***************************************************************
; PSET4X4 Test Program
;***************************************************************

            org     $3000

; --- Include the graphics routines ---
            include "gemini4x4.asm"

;***************************************************************
; Main Routine
;***************************************************************
MAIN:
; --- 1. Clear VRAM ---
            ldx     #$0100      ; VRAM start address
            ldab    #$03        ; Loop counter high byte (768 = $0300)
CLRLOOP_OUTER:
            clra
CLRLOOP_INNER:
            staa    0,x
            inx
            cpx     #$0400      ; VRAM end address + 1
            bne     CLRLOOP_INNER
            decb
            bne     CLRLOOP_OUTER ; This is a simplified loop

; --- 2. Set parameters and call PSET4X4 ---
            ldaa    #30         ; X = 30
            staa    PSET_X
            ldaa    #22         ; Y = 22
            staa    PSET_Y
            ldaa    #$01        ; Mode = Set
            staa    PSET_MODE
            ldaa    #$FF        ; Right half pattern (All dots on)
            staa    PSET_PAT1
            ldaa    #$FF        ; Left half pattern (All dots on)
            staa    PSET_PAT2

            jsr     PSET4X4     ; Draw the 4x4 sprite

; --- 3. Infinite loop ---
ENDLOOP:
            bra     ENDLOOP

            end
