            ORG     $2200

****************************************************************
* PSET2X2 - Plot a 2x2 pattern
*
* Entry: Parameters set in the P2X2_PARAMS block.
****************************************************************
PSET2X2:
* --- Step 1: Classify the case based on coordinate parity ---

            LDAA    P2X2_Y      ; Load Y coordinate
            LSRA                ; Check if Y is even or odd. LSB -> Carry
            BCC     Y_IS_EVEN   ; If Carry is clear, Y was even.

* --- Y is ODD (handles vertical 2-cell and 4-cell cases) ---
            LDAA    P2X2_X      ; Load X coordinate
            LSRA                ; Check if X is even or odd.
            BCS     X_IS_ODD_Y_ODD ; If X is odd, branch past the JMP
            JMP     HANDLE_2_V  ; Y is odd, X is even -> Vertical 2-cell case
X_IS_ODD_Y_ODD:
            JMP     HANDLE_4_CELL ; Y is odd, X is odd  -> 4-cell case

Y_IS_EVEN:
* --- Y is EVEN (handles 1-cell and horizontal 2-cell cases) ---
            LDAA    P2X2_X      ; Load X coordinate
            LSRA                ; Check if X is even or odd.
            BCC     HANDLE_1_CELL ; Y is even, X is even -> 1-cell case
            JMP     HANDLE_2_H  ; Y is even, X is odd  -> Horizontal 2-cell case


****************************************************************
* Placeholder Handlers for each case
****************************************************************
HANDLE_1_CELL:
* This is the optimized path for when the 2x2 sprite fits perfectly
* within a single character cell.

* --- Calculate VRAM address for the cell (X/2, Y/2) ---
            LDAA    P2X2_Y      ; Y_char = Y / 2
            LSRA
            STAA    TEMP_X_LO
            CLR     TEMP_X_HI
            LDAB    #5
SHIFT_LOOP_1C:
            ASL     TEMP_X_LO
            ROL     TEMP_X_HI
            DECB
            BNE     SHIFT_LOOP_1C ; TEMP_X_HI:LO now holds (Y_char * 32)

            LDAA    P2X2_X      ; X_char = X / 2
            LSRA
            ADDA    TEMP_X_LO
            STAA    TEMP_X_LO
            LDAA    TEMP_X_HI
            ADCA    #$01
            STAA    TEMP_X_HI
            LDX     TEMP_X_HI   ; X now holds the VRAM address

* --- RMW for the single cell ---
            LDAA    P2X2_PAT    ; Load the pattern to apply
            JSR     UPDATE_CELL_SUB
            RTS                 ; Done with the 1-cell case

HANDLE_2_H:
* Y is even, X is odd. The pattern spans two horizontal cells.

* --- 1. UPDATE LEFT CELL ---
* The left half of the 2x2 pattern (TL, BL) is drawn on the
* right side of the left character cell.

* --- Calculate VRAM address for the left cell (X/2, Y/2) ---
            LDAA    P2X2_Y
            LSRA                ; Y_char = Y / 2
            STAA    TEMP_X_LO
            CLR     TEMP_X_HI
            LDAB    #5
SHIFT_LOOP_2H_L:
            ASL     TEMP_X_LO
            ROL     TEMP_X_HI
            DECB
            BNE     SHIFT_LOOP_2H_L ; TEMP_X_HI:LO now holds (Y_char * 32)

            LDAA    P2X2_X
            LSRA                ; X_char = (X-1)/2, since X is odd
            ADDA    TEMP_X_LO
            STAA    TEMP_X_LO
            LDAA    TEMP_X_HI
            ADCA    #$01
            STAA    TEMP_X_HI
            LDX     TEMP_X_HI   ; X now holds the VRAM address for the left cell

* --- Generate pattern for the left cell ---
            LDAA    P2X2_PAT    ; Load original pattern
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
            LDAA    P2X2_PAT    ; Load original pattern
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
            LDAA    P2X2_Y
            LSRA                ; Y_char = (Y-1)/2, since Y is odd
            STAA    TEMP_X_LO
            CLR     TEMP_X_HI
            LDAB    #5
SHIFT_LOOP_2V_T:
            ASL     TEMP_X_LO
            ROL     TEMP_X_HI
            DECB
            BNE     SHIFT_LOOP_2V_T ; TEMP_X_HI:LO now holds (Y_char * 32)

            LDAA    P2X2_X
            LSRA                ; X_char = X/2, since X is even
            ADDA    TEMP_X_LO
            STAA    TEMP_X_LO
            LDAA    TEMP_X_HI
            ADCA    #$01
            STAA    TEMP_X_HI
            LDX     TEMP_X_HI   ; X now holds the VRAM address for the top cell

* --- Generate pattern for the top cell ---
            LDAA    P2X2_PAT    ; Load original pattern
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
            LDAA    P2X2_PAT    ; Load original pattern
            ANDA    #%0101      ; Isolate bottom half (%00_BR_00_BL)
            ASLA                ; Shift to top side of cell
*                               ; %0_BR_0_BL_0 -> %BR_0_BL_0_0

* --- RMW for the bottom cell ---
            JSR     UPDATE_CELL_SUB ; Pass pattern in ACCA
            RTS

HANDLE_4_CELL:
*            ; (ここに4セルにまたがる場合の処理を実装)
* Y is odd, X is odd. The pattern spans four cells in a 2x2 grid.

* --- 1. UPDATE TOP-LEFT CELL ---
* --- Calculate VRAM address for the top-left cell (X/2, (Y-1)/2) ---
            LDAA    P2X2_Y
            LSRA                ; Y_char = (Y-1)/2
            STAA    TEMP_X_LO
            CLR     TEMP_X_HI
            LDAB    #5
SHIFT_LOOP_4C:
            ASL     TEMP_X_LO
            ROL     TEMP_X_HI
            DECB
            BNE     SHIFT_LOOP_4C

            LDAA    P2X2_X
            LSRA                ; X_char = (X-1)/2
            ADDA    TEMP_X_LO
            STAA    TEMP_X_LO
            LDAA    TEMP_X_HI
            ADCA    #$01        ; Add VRAM base address high byte ($10xx) and carry
            STAA    TEMP_X_HI
            LDX     TEMP_X_HI   ; X = Top-Left cell VRAM address
            STX     H4C_ADDR_SAVE ; Save TL address in safe temp storage

* --- Generate pattern for TL cell (gets sprite's TL dot at cell's BR position) ---
            LDAA    P2X2_PAT    ; Load original pattern
            ANDA    #%0010      ; Isolate sprite's TL dot (bit 1)
            ASLA                ; Shift to cell's BR dot position (bit 2)
            JSR     UPDATE_CELL_SUB ; Pass pattern in ACCA

* --- 2. UPDATE TOP-RIGHT CELL ---
            LDX     H4C_ADDR_SAVE ; Restore TL address
            INX                 ; X = Top-Right cell VRAM address
* --- Generate pattern for TR cell (gets sprite's TR dot at cell's BL position) ---
            LDAA    P2X2_PAT    ; Load original pattern
            ANDA    #%1000      ; Isolate TR dot
            LSRA                ; Shift bit 3 to bit 2
            LSRA                ; Shift bit 2 to bit 1
            LSRA                ; Shift bit 1 to bit 0 (BL position)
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
            LDAA    P2X2_PAT    ; Load original pattern
            ANDA    #%0001      ; Isolate BL dot
            ASLA                ; Shift bit 0 to bit 1
            ASLA                ; Shift bit 1 to bit 2
            ASLA                ; Shift bit 2 to bit 3 (TR position)
            JSR     UPDATE_CELL_SUB ; Pass pattern in ACCA

* --- 4. UPDATE BOTTOM-RIGHT CELL ---
            INX                 ; X = Bottom-Right cell VRAM address
* --- Generate pattern for BR cell (gets sprite's BR dot at cell's TL position) ---
            LDAA    P2X2_PAT    ; Load original pattern
            ANDA    #%0100      ; Isolate BR dot
            LSRA                ; Shift bit 2 to bit 1 (TL position)
            JSR     UPDATE_CELL_SUB ; Pass pattern in ACCA

            RTS


****************************************************************
* Common Subroutines
****************************************************************
UPDATE_CELL_SUB:
* Entry: X = VRAM address, ACCA = Pattern to apply
            STAA    UCS_TEMP_A  ; Save the pattern to apply in its private temp
            LDAA    ,X          ; Read current character code from VRAM
            JSR     DECODE_SUB  ; ACCA = current_pattern
            STAA    UCS_TEMP_B  ; Save current_pattern in private temp
            LDAA    UCS_TEMP_A  ; Restore pattern to apply into ACCA
            LDAB    P2X2_MODE
            CMPB    #$01
            BEQ     MODE_SET_SUB
            CMPB    #$00
            BEQ     MODE_CLR_SUB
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
ENCODE_AND_WRITE:
            JSR     ENCODE_SUB_ONLY
            STAA    ,X
            RTS

DECODE_SUB:
* Entry: ACCA = Character code | Return: ACCA = Cell pattern
* This implements the modular inverse of "multiply by 3".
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

ENCODE_SUB_ONLY:
* Entry: ACCA = Cell pattern | Return: ACCA = Character code
            STAA    TEMP_A
            ASLA
            ADDA    TEMP_A
            ANDA    #$0F
            RTS

****************************************************************
* Temporary variables from PSET, reused here
****************************************************************
TEMP_X_HI   RMB     1       ; Temp for 16-bit calculations
TEMP_X_LO   RMB     1
TEMP_A      RMB     1       ; General purpose temp for ACCA
TEMP_B      RMB     1       ; General purpose temp for ACCB
* NOTE: The following is a pseudo-instruction for clarity.
* The assembler must expand 'ABX' into a valid 16-bit addition.
* For example:
*   STX  TEMP_X_HI
*   ADDB TEMP_X_LO
*   STAB TEMP_X_LO
*   LDAA #0
*   ADCA TEMP_X_HI
*   LDX  TEMP_X_HI

****************************************************************
* Parameter Block for PSET2X2
****************************************************************
            ORG     $2400
P2X2_PARAMS:
P2X2_X      RMB     1       ; X-coordinate (0-63)
P2X2_Y      RMB     1       ; Y-coordinate (0-47)
P2X2_MODE   RMB     1       ; Plot mode ($00=Clear, $01=Set, $FF=Invert)
P2X2_PAT    RMB     1       ; 2x2 pattern to plot

H4C_ADDR_SAVE RMB   2       ; Safe temp storage for HANDLE_4_CELL's base address

UCS_TEMP_A    RMB   1       ; Private temp var for UPDATE_CELL_SUB
UCS_TEMP_B    RMB   1       ; Private temp var for UPDATE_CELL_SUB
            END