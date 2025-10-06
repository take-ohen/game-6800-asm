            org     $2200

;***************************************************************
; SECTION 1: PUBLIC API
;***************************************************************

;***************************************************************
; PSET4X4 - Plot a 4x4 sprite pattern
;
; Entry: Parameters set in the PSET_PARAMS block.
;        PSET_X, PSET_Y: Top-left coordinate of the 4x4 sprite.
;        PSET_MODE:      Plot mode.
;        PSET_PAT1:      Right half pattern (Top-Right, Bottom-Right).
;        PSET_PAT2:      Left half pattern (Top-Left, Bottom-Left).
;
; Note: This routine reuses the PSET_PARAMS block to pass
;       data to the PSET2X2 subroutine. It saves and restores
;       original parameter values to be non-destructive.
;***************************************************************
PSET4X4:
; --- Save original parameters ---
            ldaa    PSET_X
            staa    P4X4_TEMP_X     ; Save original X
            ldaa    PSET_Y
            staa    P4X4_TEMP_Y     ; Save original Y
            ldx     PSET_PAT1       ; Use X reg to save both pattern bytes
            stx     P4X4_TEMP_PAT   ; Save original PAT1 and PAT2

; --- 1. Plot Top-Left 2x2 quadrant ---
; Coords (X, Y) are already correct. Mode is already correct.
; Extract and set pattern (upper nibble of original PSET_PAT2).
            ldaa    P4X4_TEMP_PAT+1 ; Load original PAT2 (Left half)
            lsra                    ; 0->A->[C]
            lsra
            lsra
            lsra                    ; A = Top-Left 2x2 pattern
            staa    PSET_PAT1       ; Set pattern for PSET2X2
            jsr     PSET2X2

; --- 2. Plot Top-Right 2x2 quadrant ---
; Set coordinates to (X+2, Y).
            ldaa    P4X4_TEMP_X     ; Restore original X
            adda    #2
            staa    PSET_X
; Extract and set pattern (upper nibble of original PSET_PAT1).
            ldaa    P4X4_TEMP_PAT   ; Load original PAT1 (Right half)
            lsra
            lsra
            lsra
            lsra                    ; A = Top-Right 2x2 pattern
            staa    PSET_PAT1
            jsr     PSET2X2

; --- 3. Plot Bottom-Left 2x2 quadrant ---
; Set coordinates to (X, Y+2).
            ldaa    P4X4_TEMP_X     ; Restore original X
            staa    PSET_X
            ldaa    P4X4_TEMP_Y     ; Restore original Y
            adda    #2
            staa    PSET_Y
; Extract and set pattern (lower nibble of original PSET_PAT2).
            ldaa    P4X4_TEMP_PAT+1 ; Load original PAT2 (Left half)
            anda    #$0F            ; A = Bottom-Left 2x2 pattern
            staa    PSET_PAT1
            jsr     PSET2X2

; --- 4. Plot Bottom-Right 2x2 quadrant ---
; Set coordinates to (X+2, Y+2).
            ldaa    P4X4_TEMP_X     ; Restore original X
            adda    #2
            staa    PSET_X
; Y is already Y+2 from the previous step.
; Extract and set pattern (lower nibble of original PSET_PAT1).
            ldaa    P4X4_TEMP_PAT   ; Load original PAT1 (Right half)
            anda    #$0F            ; A = Bottom-Right 2x2 pattern
            staa    PSET_PAT1
            jsr     PSET2X2

; --- Restore original parameters and return ---
            ldaa    P4X4_TEMP_X     ; Restore original X
            staa    PSET_X
            ldaa    P4X4_TEMP_Y     ; Restore original Y
            staa    PSET_Y
            ldx     P4X4_TEMP_PAT   ; Restore original PAT1 and PAT2
            stx     PSET_PAT1
            rts

;***************************************************************
; PSET2X2 - Plot a 2x2 sprite pattern
;
; Entry: Parameters set in the PSET_PARAMS block.
;        PSET_X, PSET_Y: Top-left coordinate of the 2x2 sprite.
;        PSET_MODE:      Plot mode.
;        PSET_PAT1:      4-bit pattern for the 2x2 sprite.
;***************************************************************
PSET2X2:
; --- Step 1: Classify the case based on coordinate parity ---

            ldaa    PSET_Y      ; Load Y coordinate
            lsra                ; Check if Y is even or odd. LSB -> Carry
            bcc     Y_IS_EVEN   ; If Carry is clear, Y was even.

; --- Y is ODD (handles vertical 2-cell and 4-cell cases) ---
            ldaa    PSET_X      ; Load X coordinate
            lsra                ; Check if X is even or odd.
            bcs     X_IS_ODD_Y_ODD ; If X is odd, branch past the JMP
            jmp     HANDLE_2_V  ; Y is odd, X is even -> Vertical 2-cell case
X_IS_ODD_Y_ODD:
            jmp     HANDLE_4_CELL ; Y is odd, X is odd  -> 4-cell case

Y_IS_EVEN:
; --- Y is EVEN (handles 1-cell and horizontal 2-cell cases) ---
            ldaa    PSET_X      ; Load X coordinate
            lsra                ; Check if X is even or odd.
            bcc     HANDLE_1_CELL ; Y is even, X is even -> 1-cell case
            jmp     HANDLE_2_H  ; Y is even, X is odd  -> Horizontal 2-cell case


;***************************************************************
; SECTION 2: INTERNAL SUBROUTINES
;***************************************************************

HANDLE_1_CELL:
; This is the optimized path for when the 2x2 sprite fits perfectly
; within a single character cell.

; --- Calculate VRAM address for the cell (X/2, Y/2) ---
            ldaa    PSET_Y      ; Y_char = Y / 2
            lsra
            staa    TEMP_X_LO
            clr     TEMP_X_HI
            ldab    #5
SHIFT_LOOP_1C:
            asl     TEMP_X_LO
            rol     TEMP_X_HI
            decb
            bne     SHIFT_LOOP_1C ; TEMP_X_HI:LO now holds (Y_char * 32)

            ldaa    PSET_X      ; X_char = X / 2
            lsra
            adda    TEMP_X_LO
            staa    TEMP_X_LO
            ldaa    TEMP_X_HI
            adca    #$01
            staa    TEMP_X_HI
            ldx     TEMP_X_HI   ; X now holds the VRAM address

; --- RMW for the single cell ---
            ldaa    PSET_PAT1   ; Load the pattern to apply
            jsr     UPDATE_CELL_SUB
            rts                 ; Done with the 1-cell case

HANDLE_2_H:
; Y is even, X is odd. The pattern spans two horizontal cells.

; --- 1. UPDATE LEFT CELL ---
; The left half of the 2x2 pattern (TL, BL) is drawn on the
; right side of the left character cell.

; --- Calculate VRAM address for the left cell (X/2, Y/2) ---
            ldaa    PSET_Y
            lsra                ; Y_char = Y / 2
            staa    TEMP_X_LO
            clr     TEMP_X_HI
            ldab    #5
SHIFT_LOOP_2H_L:
            asl     TEMP_X_LO
            rol     TEMP_X_HI
            decb
            bne     SHIFT_LOOP_2H_L ; TEMP_X_HI:LO now holds (Y_char * 32)

            ldaa    PSET_X
            lsra                ; X_char = (X-1)/2, since X is odd
            adda    TEMP_X_LO
            staa    TEMP_X_LO
            ldaa    TEMP_X_HI
            adca    #$01
            staa    TEMP_X_HI
            ldx     TEMP_X_HI   ; X now holds the VRAM address for the left cell

; --- Generate pattern for the left cell ---
            ldaa    PSET_PAT1   ; Load original pattern
            anda    #%0011      ; Isolate left half (%00_00_TL_BL)
            asla                ; Shift to right side of cell
            asla                ; -> %TL_BL_00_00

; --- RMW for the left cell ---
            jsr     UPDATE_CELL_SUB ; Pass pattern in ACCA

; --- 2. UPDATE RIGHT CELL ---
; The right half of the 2x2 pattern (TR, BR) is drawn on the
; left side of the right character cell.

; --- Calculate VRAM address for the right cell ---
            inx                 ; Address is simply left_cell_addr + 1

; --- Generate pattern for the right cell ---
            ldaa    PSET_PAT1   ; Load original pattern
            anda    #%1100      ; Isolate right half (%TR_BR_00_00)
            lsra                ; Shift to left side of cell
            lsra                ; -> %00_TR_BR_00

; --- RMW for the right cell ---
            jsr     UPDATE_CELL_SUB ; Pass pattern in ACCA
            rts

HANDLE_2_V:
; Y is odd, X is even. The pattern spans two vertical cells.

; --- 1. UPDATE TOP CELL ---
; The top half of the 2x2 pattern (TL, TR) is drawn on the
; bottom side of the top character cell.

; --- Calculate VRAM address for the top cell (X/2, (Y-1)/2) ---
            ldaa    PSET_Y
            lsra                ; Y_char = (Y-1)/2, since Y is odd
            staa    TEMP_X_LO
            clr     TEMP_X_HI
            ldab    #5
SHIFT_LOOP_2V_T:
            asl     TEMP_X_LO
            rol     TEMP_X_HI
            decb
            bne     SHIFT_LOOP_2V_T ; TEMP_X_HI:LO now holds (Y_char * 32)

            ldaa    PSET_X
            lsra                ; X_char = X/2, since X is even
            adda    TEMP_X_LO
            staa    TEMP_X_LO
            ldaa    TEMP_X_HI
            adca    #$01
            staa    TEMP_X_HI
            ldx     TEMP_X_HI   ; X now holds the VRAM address for the top cell

; --- Generate pattern for the top cell ---
            ldaa    PSET_PAT1   ; Load original pattern
            anda    #%1010      ; Isolate top half (%TR_00_TL_00)
            lsra                ; Shift to bottom side of cell -> %0000_0_TR_0_TL
;                               ; %0_TR_0_TL_0 -> %00_TR_0_TL

; --- RMW for the top cell ---
            jsr     UPDATE_CELL_SUB ; Pass pattern in ACCA

; --- 2. UPDATE BOTTOM CELL ---
; The bottom half of the 2x2 pattern (BL, BR) is drawn on the
; top side of the bottom character cell.

; --- Calculate VRAM address for the bottom cell ---
            stx     TEMP_X_HI   ; Store top cell address (from X) into temp
            ldaa    #32         ; Add 32 to the 16-bit address
            adda    TEMP_X_LO
            staa    TEMP_X_LO
            ldaa    #0
            adca    TEMP_X_HI
            staa    TEMP_X_HI
            ldx     TEMP_X_HI   ; Load bottom cell address into X

; --- Generate pattern for the bottom cell ---
            ldaa    PSET_PAT1   ; Load original pattern
            anda    #%0101      ; Isolate bottom half (%00_BR_00_BL)
            asla                ; Shift to top side of cell
;                               ; %0_BR_0_BL_0 -> %BR_0_BL_0_0

; --- RMW for the bottom cell ---
            jsr     UPDATE_CELL_SUB ; Pass pattern in ACCA
            rts

HANDLE_4_CELL:
; Y is odd, X is odd. The pattern spans four cells in a 2x2 grid.

; --- 1. UPDATE TOP-LEFT CELL ---
; --- Calculate VRAM address for the top-left cell (X/2, (Y-1)/2) ---
            ldaa    PSET_Y
            lsra                ; Y_char = (Y-1)/2
            staa    TEMP_X_LO
            clr     TEMP_X_HI
            ldab    #5
SHIFT_LOOP_4C:
            asl     TEMP_X_LO
            rol     TEMP_X_HI
            decb
            bne     SHIFT_LOOP_4C ;TEMP_X = Y/2 *32

            ldaa    PSET_X
            lsra                ; X_char = (X-1)/2
            adda    TEMP_X_LO
            staa    TEMP_X_LO
            ldaa    TEMP_X_HI
            adca    #$01        ; Add VRAM base address high byte and carry
            staa    TEMP_X_HI
            ldx     TEMP_X_HI   ; X = Top-Left cell VRAM address
            stx     H4C_ADDR_SAVE ; Save Top-Left cell address

; --- Generate pattern for TL cell (gets sprite's TL dot at cell's BR position) ---
            ldaa    PSET_PAT1   ; Load original pattern
            anda    #%0010      ; Isolate sprite's TL dot (bit 1)
            asla                ; Shift to cell's BR dot position (bit 2) A = %0100
            jsr     UPDATE_CELL_SUB ; Pass pattern in ACCA

; --- 2. UPDATE TOP-RIGHT CELL ---
            ldx     H4C_ADDR_SAVE ; Restore TL address
            inx                 ; X = Top-Right cell VRAM address
; --- Generate pattern for TR cell (gets sprite's TR dot at cell's BL position) ---
            ldaa    PSET_PAT1   ; Load original pattern
            anda    #%1000      ; Isolate TR dot
            lsra                ; Shift bit 3 to bit 2 (not a typo, this is wrong)
            lsra                ; Shift bit 2 to bit 1
            lsra                ; Shift bit 1 to bit 0 (BL position) A = %0001
            jsr     UPDATE_CELL_SUB ; Pass pattern in ACCA

; --- 3. UPDATE BOTTOM-LEFT CELL ---
; Calculate bottom-left cell address (top-left + 32)
            ldx     H4C_ADDR_SAVE ; Restore TL address
            stx     TEMP_X_HI   ; Store top cell address (from X) into temp
            ldaa    #32         ; Add 32 to the 16-bit address
            adda    TEMP_X_LO
            staa    TEMP_X_LO
            ldaa    #0
            adca    TEMP_X_HI
            staa    TEMP_X_HI
            ldx     TEMP_X_HI   ; Load bottom cell address into X
; --- Generate pattern for BL cell (gets sprite's BL dot at cell's TR position) ---
            ldaa    PSET_PAT1   ; Load original pattern
            anda    #%0001      ; Isolate BL dot
            asla                ; Shift bit 0 to bit 1
            asla                ; Shift bit 1 to bit 2
            asla                ; Shift bit 2 to bit 3 (TR position)
            jsr     UPDATE_CELL_SUB ; Pass pattern in ACCA

; --- 4. UPDATE BOTTOM-RIGHT CELL ---
            inx                 ; X = Bottom-Right cell VRAM address
; --- Generate pattern for BR cell (gets sprite's BR dot at cell's TL position) ---
            ldaa    PSET_PAT1   ; Load original pattern
            anda    #%0100      ; Isolate BR dot
            lsra                ; Shift bit 2 to bit 1 (TL position)
            jsr     UPDATE_CELL_SUB ; Pass pattern in ACCA

            rts


UPDATE_CELL_SUB:
; Entry: X = VRAM address, ACCA = Pattern to apply
            staa    UCS_TEMP_A  ; Save the pattern to apply in its private temp
            ldaa    0,x          ; Read current character code from VRAM
            jsr     DECODE_SUB  ; ACCA = current_pattern
            staa    UCS_TEMP_B  ; Save current_pattern in private temp
            ldaa    UCS_TEMP_A  ; Restore pattern to apply into ACCA
            ldab    PSET_MODE
            cmpb    #$01
            beq     MODE_SET_SUB
            cmpb    #$00
            beq     MODE_CLR_SUB
; MODE_XOR_SUB:
            eora    UCS_TEMP_B
            bra     ENCODE_AND_WRITE
MODE_SET_SUB:
            oraa    UCS_TEMP_B
            bra     ENCODE_AND_WRITE
MODE_CLR_SUB:
            ldab    UCS_TEMP_B
            coma
            staa    UCS_TEMP_A  ; Use its own private temp, which is free now
            andb    UCS_TEMP_A
            tba
ENCODE_AND_WRITE:
            jsr     ENCODE_SUB_ONLY
            staa    0,x
            rts

;***************************************************************
; DECODE_SUB - Convert a character code back to a 4-bit cell pattern.
;
;   This routine performs the inverse of ENCODE_SUB_ONLY. It takes a
;   character code from VRAM and decodes it back into the original
;   4-bit cell pattern, allowing for logical operations like OR, AND, XOR.
;
;   Character Code (ACCA input):
;   A value from 0-15 read from VRAM.
;
;   Calculation: Pattern = (Character Code * 11) MOD 16
;   This is the modular multiplicative inverse of "multiply by 3".
;   Example: Code $0E (14)
;   (14 * 11) MOD 16 = 154 MOD 16 = 10 -> ACCA = $0A (%1010)
;
;   Resulting Cell Pattern (ACCA output):
;   Bit: 3  2  1  0
;        |  |  |  |
;        TR BR TL BL
;
; Entry: ACCA = Character code (0-15)
; Return: ACCA = Cell pattern (0-15)
;***************************************************************
DECODE_SUB:
            cmpa    #15
            bhi     DECODE_BLANK ; If A > 15, it's not a graphic char

; --- It's a graphic character, proceed with calculation ---
; The formula is (code * 11) & $0F.
            staa    TEMP_A      ; Save original code
            asla                ; A = code * 2
            asla                ; A = code * 4
            staa    TEMP_B      ; Save code * 4
            asla                ; A = code * 8
            adda    TEMP_B      ; A = (code * 8) + (code * 4) = code * 12
            suba    TEMP_A      ; A = (code * 12) - code = code * 11
            anda    #$0F
            rts

DECODE_BLANK:
            ldaa    #$00        ; Return blank pattern
            rts

;***************************************************************
; ENCODE_SUB_ONLY - Convert a 4-bit cell pattern to a character code.
;
;   This routine takes a 4-bit pattern representing the four dots
;   in a 2x2 cell and converts it into a unique character code (0-15)
;   for VRAM.
;
;   Cell Pattern (ACCA input):
;   .-----------.
;   | TL | TR |    Corresponds to a 4-bit value:
;   |----+----|
;   | BL | BR |    Bit: 3  2  1  0
;   '-----------'       |  |  |  |
;                       TR BR TL BL
;
;   Example: Pattern %1010 (TR and TL dots are on) -> ACCA = $0A (10)
;
;   Calculation: Character Code = (Pattern * 3) MOD 16
;   Example: (10 * 3) MOD 16 = 30 MOD 16 = 14 -> ACCA = $0E
;
; Entry: ACCA = Cell pattern (0-15)
; Return: ACCA = Character code (0-15)
;***************************************************************
ENCODE_SUB_ONLY:
            staa    TEMP_A
            asla
            adda    TEMP_A
            anda    #$0F
            rts


;***************************************************************
; SECTION 3: RAM VARIABLE DEFINITIONS
;***************************************************************
            org     $2500

; --- Global Parameter Block for PSET routines ---
PSET_PARAMS:
PSET_X      rmb     1       ; X-coordinate (0-63)
PSET_Y      rmb     1       ; Y-coordinate (0-47)
PSET_MODE   rmb     1       ; Plot mode ($00=Clear, $01=Set, $02=Overwrite, $FF=Invert)
PSET_PAT1   rmb     1       ; Primary pattern byte (2x2 pat / 4x4 right half)
PSET_PAT2   rmb     1       ; Secondary pattern byte (4x4 left half)

; --- PSET4X4 private temporary variables ---
P4X4_TEMP_X   rmb   1       ; Stores original X for PSET4X4
P4X4_TEMP_Y   rmb   1       ; Stores original Y for PSET4X4
P4X4_TEMP_PAT rmb   2       ; Stores original pattern for PSET4X4

; --- HANDLE_4_CELL private temporary variable ---
H4C_ADDR_SAVE rmb   2       ; Stores top-left cell address for HANDLE_4_CELL

; --- UPDATE_CELL_SUB private temporary variables ---
UCS_TEMP_A    rmb   1       ; Stores pattern to apply
UCS_TEMP_B    rmb   1       ; Stores current cell pattern

; --- General purpose temporary variables ---
TEMP_X_HI   rmb     1       ; Temp for 16-bit calculations
TEMP_X_LO   rmb     1
TEMP_A      rmb     1       ; General purpose temp for ACCA
TEMP_B      rmb     1       ; General purpose temp for ACCB

TEMP_KEY    rmb     1       ; key buffer

            end