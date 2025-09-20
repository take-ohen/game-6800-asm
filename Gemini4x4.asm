            ORG     $2200

****************************************************************
* SECTION 1: PUBLIC API
****************************************************************

****************************************************************
* PSET4X4 - Plot a 4x4 sprite pattern
*
* Entry: Parameters set in the PSET_PARAMS block.
*        PSET_X, PSET_Y: Top-left coordinate of the 4x4 sprite.
*        PSET_MODE:      Plot mode.
*        PSET_PAT1:      Right half pattern (Top-Right, Bottom-Right).
*        PSET_PAT2:      Left half pattern (Top-Left, Bottom-Left).
*
* Note: This routine reuses the PSET_PARAMS block to pass
*       data to the PSET2X2 subroutine. It saves and restores
*       original parameter values to be non-destructive.
****************************************************************
PSET4X4:
* --- Save original parameters ---
            LDAA    PSET_X
            STAA    P4X4_TEMP_X     ; Save original X
            LDAA    PSET_Y
            STAA    P4X4_TEMP_Y     ; Save original Y
            LDX     PSET_PAT1       ; Use X reg to save both pattern bytes
            STX     P4X4_TEMP_PAT   ; Save original PAT1 and PAT2

* --- 1. Plot Top-Left 2x2 quadrant ---
* Coords (X, Y) are already correct. Mode is already correct.
* Extract and set pattern (upper nibble of original PSET_PAT2).
            LDAA    P4X4_TEMP_PAT+1 ; Load original PAT2 (Left half)
            LSRA
            LSRA
            LSRA
            LSRA                    ; A = Top-Left 2x2 pattern
            STAA    PSET_PAT1       ; Set pattern for PSET2X2
            JSR     PSET2X2

* --- 2. Plot Top-Right 2x2 quadrant ---
* Set coordinates to (X+2, Y).
            LDAA    P4X4_TEMP_X     ; Restore original X
            ADDA    #2
            STAA    PSET_X
* Extract and set pattern (upper nibble of original PSET_PAT1).
            LDAA    P4X4_TEMP_PAT   ; Load original PAT1 (Right half)
            LSRA
            LSRA
            LSRA
            LSRA                    ; A = Top-Right 2x2 pattern
            STAA    PSET_PAT1
            JSR     PSET2X2

* --- 3. Plot Bottom-Left 2x2 quadrant ---
* Set coordinates to (X, Y+2).
            LDAA    P4X4_TEMP_X     ; Restore original X
            STAA    PSET_X
            LDAA    P4X4_TEMP_Y     ; Restore original Y
            ADDA    #2
            STAA    PSET_Y
* Extract and set pattern (lower nibble of original PSET_PAT2).
            LDAA    P4X4_TEMP_PAT+1 ; Load original PAT2 (Left half)
            ANDA    #$0F            ; A = Bottom-Left 2x2 pattern
            STAA    PSET_PAT1
            JSR     PSET2X2

* --- 4. Plot Bottom-Right 2x2 quadrant ---
* Set coordinates to (X+2, Y+2).
            LDAA    P4X4_TEMP_X     ; Restore original X
            ADDA    #2
            STAA    PSET_X
* Y is already Y+2 from the previous step.
* Extract and set pattern (lower nibble of original PSET_PAT1).
            LDAA    P4X4_TEMP_PAT   ; Load original PAT1 (Right half)
            ANDA    #$0F            ; A = Bottom-Right 2x2 pattern
            STAA    PSET_PAT1
            JSR     PSET2X2

* --- Restore original parameters and return ---
            LDAA    P4X4_TEMP_X     ; Restore original X
            STAA    PSET_X
            LDAA    P4X4_TEMP_Y     ; Restore original Y
            STAA    PSET_Y
            LDX     P4X4_TEMP_PAT   ; Restore original PAT1 and PAT2
            STX     PSET_PAT1
            RTS

****************************************************************
* PSET2X2 - Plot a 2x2 sprite pattern
*
* Entry: Parameters set in the PSET_PARAMS block.
*        PSET_X, PSET_Y: Top-left coordinate of the 2x2 sprite.
*        PSET_MODE:      Plot mode.
*        PSET_PAT1:      4-bit pattern for the 2x2 sprite.
****************************************************************
PSET2X2:
* --- Step 1: Classify the case based on coordinate parity ---

            LDAA    PSET_Y      ; Load Y coordinate
            LSRA                ; Check if Y is even or odd. LSB -> Carry
            BCC     Y_IS_EVEN   ; If Carry is clear, Y was even.

* --- Y is ODD (handles vertical 2-cell and 4-cell cases) ---
            LDAA    PSET_X      ; Load X coordinate
            LSRA                ; Check if X is even or odd.
            BCS     X_IS_ODD_Y_ODD ; If X is odd, branch past the JMP
            JMP     HANDLE_2_V  ; Y is odd, X is even -> Vertical 2-cell case
X_IS_ODD_Y_ODD:
            JMP     HANDLE_4_CELL ; Y is odd, X is odd  -> 4-cell case

Y_IS_EVEN:
* --- Y is EVEN (handles 1-cell and horizontal 2-cell cases) ---
            LDAA    PSET_X      ; Load X coordinate
            LSRA                ; Check if X is even or odd.
            BCC     HANDLE_1_CELL ; Y is even, X is even -> 1-cell case
            JMP     HANDLE_2_H  ; Y is even, X is odd  -> Horizontal 2-cell case


****************************************************************
* SECTION 2: INTERNAL SUBROUTINES
****************************************************************

HANDLE_1_CELL:
* This is the optimized path for when the 2x2 sprite fits perfectly
* within a single character cell.

* --- Calculate VRAM address for the cell (X/2, Y/2) ---
            LDAA    PSET_Y      ; Y_char = Y / 2
            LSRA
            STAA    TEMP_X_LO
            CLR     TEMP_X_HI
            LDAB    #5
SHIFT_LOOP_1C:
            ASL     TEMP_X_LO
            ROL     TEMP_X_HI
            DECB
            BNE     SHIFT_LOOP_1C ; TEMP_X_HI:LO now holds (Y_char * 32)

            LDAA    PSET_X      ; X_char = X / 2
            LSRA
            ADDA    TEMP_X_LO
            STAA    TEMP_X_LO
            LDAA    TEMP_X_HI
            ADCA    #$01
            STAA    TEMP_X_HI
            LDX     TEMP_X_HI   ; X now holds the VRAM address

* --- RMW for the single cell ---
            LDAA    PSET_PAT1   ; Load the pattern to apply
            JSR     UPDATE_CELL_SUB
            RTS                 ; Done with the 1-cell case

HANDLE_2_H:
* Y is even, X is odd. The pattern spans two horizontal cells.

* --- 1. UPDATE LEFT CELL ---
* The left half of the 2x2 pattern (TL, BL) is drawn on the
* right side of the left character cell.

* --- Calculate VRAM address for the left cell (X/2, Y/2) ---
            LDAA    PSET_Y
            LSRA                ; Y_char = Y / 2
            STAA    TEMP_X_LO
            CLR     TEMP_X_HI
            LDAB    #5
SHIFT_LOOP_2H_L:
            ASL     TEMP_X_LO
            ROL     TEMP_X_HI
            DECB
            BNE     SHIFT_LOOP_2H_L ; TEMP_X_HI:LO now holds (Y_char * 32)

            LDAA    PSET_X
            LSRA                ; X_char = (X-1)/2, since X is odd
            ADDA    TEMP_X_LO
            STAA    TEMP_X_LO
            LDAA    TEMP_X_HI
            ADCA    #$01
            STAA    TEMP_X_HI
            LDX     TEMP_X_HI   ; X now holds the VRAM address for the left cell

* --- Generate pattern for the left cell ---
            LDAA    PSET_PAT1   ; Load original pattern
            ANDA    #%0011      ; Isolate left half (%00_00_TL_BL)
            ASLA                ; Shift to right side of cell
            ASLA                ; -> %TL_BL_00_00

* --- RMW for the left cell ---
            JSR     UPDATE_CELL_SUB ; Pass pattern in ACCA

* --- 2. UPDATE RIGHT CELL ---
* The right half of the 2x2 pattern (TR, BR) is drawn on the
* left side of the right character cell.

* --- Calculate VRAM address for the right cell ---
            INX                 ; Address is simply left_cell_addr + 1

* --- Generate pattern for the right cell ---
            LDAA    PSET_PAT1   ; Load original pattern
            ANDA    #%1100      ; Isolate right half (%TR_BR_00_00)
            LSRA                ; Shift to left side of cell
            LSRA                ; -> %00_TR_BR_00

* --- RMW for the right cell ---
            JSR     UPDATE_CELL_SUB ; Pass pattern in ACCA
            RTS

HANDLE_2_V:
* Y is odd, X is even. The pattern spans two vertical cells.

* --- 1. UPDATE TOP CELL ---
* The top half of the 2x2 pattern (TL, TR) is drawn on the
* bottom side of the top character cell.

* --- Calculate VRAM address for the top cell (X/2, (Y-1)/2) ---
            LDAA    PSET_Y
            LSRA                ; Y_char = (Y-1)/2, since Y is odd
            STAA    TEMP_X_LO
            CLR     TEMP_X_HI
            LDAB    #5
SHIFT_LOOP_2V_T:
            ASL     TEMP_X_LO
            ROL     TEMP_X_HI
            DECB
            BNE     SHIFT_LOOP_2V_T ; TEMP_X_HI:LO now holds (Y_char * 32)

            LDAA    PSET_X
            LSRA                ; X_char = X/2, since X is even
            ADDA    TEMP_X_LO
            STAA    TEMP_X_LO
            LDAA    TEMP_X_HI
            ADCA    #$01
            STAA    TEMP_X_HI
            LDX     TEMP_X_HI   ; X now holds the VRAM address for the top cell

* --- Generate pattern for the top cell ---
            LDAA    PSET_PAT1   ; Load original pattern
            ANDA    #%1010      ; Isolate top half (%TR_00_TL_00)
            LSRA                ; Shift to bottom side of cell -> %0000_0_TR_0_TL
*                               ; %0_TR_0_TL_0 -> %00_TR_0_TL

* --- RMW for the top cell ---
            JSR     UPDATE_CELL_SUB ; Pass pattern in ACCA

* --- 2. UPDATE BOTTOM CELL ---
* The bottom half of the 2x2 pattern (BL, BR) is drawn on the
* top side of the bottom character cell.

* --- Calculate VRAM address for the bottom cell ---
            STX     TEMP_X_HI   ; Store top cell address (from X) into temp
            LDAA    #32         ; Add 32 to the 16-bit address
            ADDA    TEMP_X_LO
            STAA    TEMP_X_LO
            LDAA    #0
            ADCA    TEMP_X_HI
            STAA    TEMP_X_HI
            LDX     TEMP_X_HI   ; Load bottom cell address into X

* --- Generate pattern for the bottom cell ---
            LDAA    PSET_PAT1   ; Load original pattern
            ANDA    #%0101      ; Isolate bottom half (%00_BR_00_BL)
            ASLA                ; Shift to top side of cell
*                               ; %0_BR_0_BL_0 -> %BR_0_BL_0_0

* --- RMW for the bottom cell ---
            JSR     UPDATE_CELL_SUB ; Pass pattern in ACCA
            RTS

HANDLE_4_CELL:
* Y is odd, X is odd. The pattern spans four cells in a 2x2 grid.

* --- 1. UPDATE TOP-LEFT CELL ---
* --- Calculate VRAM address for the top-left cell (X/2, (Y-1)/2) ---
            LDAA    PSET_Y
            LSRA                ; Y_char = (Y-1)/2
            STAA    TEMP_X_LO
            CLR     TEMP_X_HI
            LDAB    #5
SHIFT_LOOP_4C:
            ASL     TEMP_X_LO
            ROL     TEMP_X_HI
            DECB
            BNE     SHIFT_LOOP_4C ;TEMP_X = Y/2 *32

            LDAA    PSET_X
            LSRA                ; X_char = (X-1)/2
            ADDA    TEMP_X_LO
            STAA    TEMP_X_LO
            LDAA    TEMP_X_HI
            ADCA    #$01        ; Add VRAM base address high byte and carry
            STAA    TEMP_X_HI
            LDX     TEMP_X_HI   ; X = Top-Left cell VRAM address
            STX     H4C_ADDR_SAVE ; Save Top-Left cell address

* --- Generate pattern for TL cell (gets sprite's TL dot at cell's BR position) ---
            LDAA    PSET_PAT1   ; Load original pattern
            ANDA    #%0010      ; Isolate sprite's TL dot (bit 1)
            ASLA                ; Shift to cell's BR dot position (bit 2) A = %0100
            JSR     UPDATE_CELL_SUB ; Pass pattern in ACCA

* --- 2. UPDATE TOP-RIGHT CELL ---
            LDX     H4C_ADDR_SAVE ; Restore TL address
            INX                 ; X = Top-Right cell VRAM address
* --- Generate pattern for TR cell (gets sprite's TR dot at cell's BL position) ---
            LDAA    PSET_PAT1   ; Load original pattern
            ANDA    #%1000      ; Isolate TR dot
            LSRA                ; Shift bit 3 to bit 2 (not a typo, this is wrong)
            LSRA                ; Shift bit 2 to bit 1
            LSRA                ; Shift bit 1 to bit 0 (BL position) A = %0001
            JSR     UPDATE_CELL_SUB ; Pass pattern in ACCA

* --- 3. UPDATE BOTTOM-LEFT CELL ---
* Calculate bottom-left cell address (top-left + 32)
            LDX     H4C_ADDR_SAVE ; Restore TL address
            STX     TEMP_X_HI   ; Store top cell address (from X) into temp
            LDAA    #32         ; Add 32 to the 16-bit address
            ADDA    TEMP_X_LO
            STAA    TEMP_X_LO
            LDAA    #0
            ADCA    TEMP_X_HI
            STAA    TEMP_X_HI
            LDX     TEMP_X_HI   ; Load bottom cell address into X
* --- Generate pattern for BL cell (gets sprite's BL dot at cell's TR position) ---
            LDAA    PSET_PAT1   ; Load original pattern
            ANDA    #%0001      ; Isolate BL dot
            ASLA                ; Shift bit 0 to bit 1
            ASLA                ; Shift bit 1 to bit 2
            ASLA                ; Shift bit 2 to bit 3 (TR position)
            JSR     UPDATE_CELL_SUB ; Pass pattern in ACCA

* --- 4. UPDATE BOTTOM-RIGHT CELL ---
            INX                 ; X = Bottom-Right cell VRAM address
* --- Generate pattern for BR cell (gets sprite's BR dot at cell's TL position) ---
            LDAA    PSET_PAT1   ; Load original pattern
            ANDA    #%0100      ; Isolate BR dot
            LSRA                ; Shift bit 2 to bit 1 (TL position)
            JSR     UPDATE_CELL_SUB ; Pass pattern in ACCA

            RTS


UPDATE_CELL_SUB:
* Entry: X = VRAM address, ACCA = Pattern to apply
            STAA    UCS_TEMP_A  ; Save the pattern to apply in its private temp
            LDAA    ,X          ; Read current character code from VRAM
            JSR     DECODE_SUB  ; ACCA = current_pattern
            STAA    UCS_TEMP_B  ; Save current_pattern in private temp
            LDAA    UCS_TEMP_A  ; Restore pattern to apply into ACCA
            LDAB    PSET_MODE
            CMPB    #$02
            BEQ     MODE_OERVWR_SUB
            CMPB    #$01
            BEQ     MODE_SET_SUB
            CMPB    #$00
            BEQ     MODE_CLR_SUB
* MODE_XOR_SUB:
            EORA    UCS_TEMP_B
            BRA     ENCODE_AND_WRITE
MODE_SET_SUB:
            ORAA    UCS_TEMP_B
            BRA     ENCODE_AND_WRITE
MODE_CLR_SUB:
            LDAB    UCS_TEMP_B
            COMA
            STAA    UCS_TEMP_A  ; Use its own private temp, which is free now
            ANDB    UCS_TEMP_A
            TAB
            BRA     ENCODE_AND_WRITE
MODE_OERVWR_SUB:
            LDAA    UCS_TEMP_A
ENCODE_AND_WRITE:
            JSR     ENCODE_SUB_ONLY
            STAA    ,X
            RTS

****************************************************************
* DECODE_SUB - Convert a character code back to a 4-bit cell pattern.
*
*   This routine performs the inverse of ENCODE_SUB_ONLY. It takes a
*   character code from VRAM and decodes it back into the original
*   4-bit cell pattern, allowing for logical operations like OR, AND, XOR.
*
*   Character Code (ACCA input):
*   A value from 0-15 read from VRAM.
*
*   Calculation: Pattern = (Character Code * 11) MOD 16
*   This is the modular multiplicative inverse of "multiply by 3".
*   Example: Code $0E (14)
*   (14 * 11) MOD 16 = 154 MOD 16 = 10 -> ACCA = $0A (%1010)
*
*   Resulting Cell Pattern (ACCA output):
*   Bit: 3  2  1  0
*        |  |  |  |
*        TR BR TL BL
*
* Entry: ACCA = Character code (0-15)
* Return: ACCA = Cell pattern (0-15)
****************************************************************
DECODE_SUB:
            CMPA    #15
            BHI     DECODE_BLANK ; If A > 15, it's not a graphic char

* --- It's a graphic character, proceed with calculation ---
* The formula is (code * 11) & $0F.
            STAA    TEMP_A      ; Save original code
            ASLA                ; A = code * 2
            ASLA                ; A = code * 4
            STAA    TEMP_B      ; Save code * 4
            ASLA                ; A = code * 8
            ADDA    TEMP_B      ; A = (code * 8) + (code * 4) = code * 12
            SUBA    TEMP_A      ; A = (code * 12) - code = code * 11
            ANDA    #$0F
            RTS

DECODE_BLANK:
            LDAA    #$00        ; Return blank pattern
            RTS

****************************************************************
* ENCODE_SUB_ONLY - Convert a 4-bit cell pattern to a character code.
*
*   This routine takes a 4-bit pattern representing the four dots
*   in a 2x2 cell and converts it into a unique character code (0-15)
*   for VRAM.
*
*   Cell Pattern (ACCA input):
*   .-----------.
*   | TL | TR |    Corresponds to a 4-bit value:
*   |----+----|
*   | BL | BR |    Bit: 3  2  1  0
*   '-----------'       |  |  |  |
*                       TR BR TL BL
*
*   Example: Pattern %1010 (TR and TL dots are on) -> ACCA = $0A (10)
*
*   Calculation: Character Code = (Pattern * 3) MOD 16
*   Example: (10 * 3) MOD 16 = 30 MOD 16 = 14 -> ACCA = $0E
*
* Entry: ACCA = Cell pattern (0-15)
* Return: ACCA = Character code (0-15)
****************************************************************
ENCODE_SUB_ONLY:
            STAA    TEMP_A
            ASLA
            ADDA    TEMP_A
            ANDA    #$0F
            RTS


****************************************************************
* SECTION 3: RAM VARIABLE DEFINITIONS
****************************************************************
            ORG     $2500

* --- Global Parameter Block for PSET routines ---
PSET_PARAMS:
PSET_X      RMB     1       ; X-coordinate (0-63)
PSET_Y      RMB     1       ; Y-coordinate (0-47)
PSET_MODE   RMB     1       ; Plot mode ($00=Clear, $01=Set, $02=Overwrite, $FF=Invert)
PSET_PAT1   RMB     1       ; Primary pattern byte (2x2 pat / 4x4 right half)
PSET_PAT2   RMB     1       ; Secondary pattern byte (4x4 left half)

* --- PSET4X4 private temporary variables ---
P4X4_TEMP_X   RMB   1       ; Stores original X for PSET4X4
P4X4_TEMP_Y   RMB   1       ; Stores original Y for PSET4X4
P4X4_TEMP_PAT RMB   2       ; Stores original pattern for PSET4X4

* --- HANDLE_4_CELL private temporary variable ---
H4C_ADDR_SAVE RMB   2       ; Stores top-left cell address for HANDLE_4_CELL

* --- UPDATE_CELL_SUB private temporary variables ---
UCS_TEMP_A    RMB   1       ; Stores pattern to apply
UCS_TEMP_B    RMB   1       ; Stores current cell pattern

* --- General purpose temporary variables ---
TEMP_X_HI   RMB     1       ; Temp for 16-bit calculations
TEMP_X_LO   RMB     1
TEMP_A      RMB     1       ; General purpose temp for ACCA
TEMP_B      RMB     1       ; General purpose temp for ACCB

            END