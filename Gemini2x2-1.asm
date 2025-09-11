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
            STAA    TEMP_A
            JSR     UPDATE_CELL_SUB
            RTS                 ; Done with the 1-cell case

HANDLE_2_H:
* Y is even, X is odd. The pattern spans two horizontal cells.

* --- 1. UPDATE LEFT CELL ---
* The left half of the 2x2 pattern (TL, BL) is drawn on the
* right side of the left character cell.

            LDAA    P2X2_PAT    ; Load and save original pattern before it gets clobbered
            PSHA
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
            TSX                 ; Point X to the stack
            LDAA    1,X         ; Load original pattern from stack
            ANDA    #%0011      ; Isolate left half (%00_00_TL_BL)
            ASLA                ; Shift to right side of cell
            ASLA                ; -> %TL_BL_00_00
            STAA    TEMP_A      ; Save the pattern to apply

* --- RMW for the left cell ---
            JSR     UPDATE_CELL_SUB

* --- 2. UPDATE RIGHT CELL ---
* The right half of the 2x2 pattern (TR, BR) is drawn on the
* left side of the right character cell.

* --- Calculate VRAM address for the right cell ---
            INX                 ; Address is simply left_cell_addr + 1

* --- Generate pattern for the right cell ---
            TSX                 ; Point X to the stack
            LDAA    1,X         ; Load original pattern from stack
            ANDA    #%1100      ; Isolate right half (%TR_BR_00_00)
            LSRA                ; Shift to left side of cell
            LSRA                ; -> %00_TR_BR_00
            STAA    TEMP_A      ; Save the pattern to apply

* --- RMW for the right cell ---
            JSR     UPDATE_CELL_SUB
            PULA                ; Clean up the stack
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
            LDAA    P2X2_PAT    ; Load input pattern (%TR_BR_TL_BL)
            ANDA    #%1010      ; Isolate top half (%TR_00_TL_00)
            LSRA                ; Shift to bottom side of cell
*                               ; %0_TR_0_TL_0 -> %00_TR_0_TL
            STAA    TEMP_A      ; Save the pattern to apply

* --- RMW for the top cell ---
            JSR     UPDATE_CELL_SUB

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
            LDAA    P2X2_PAT    ; Load input pattern (%TR_BR_TL_BL)
            ANDA    #%0101      ; Isolate bottom half (%00_BR_00_BL)
            ASLA                ; Shift to top side of cell
*                               ; %0_BR_0_BL_0 -> %BR_0_BL_0_0
            STAA    TEMP_A      ; Save the pattern to apply

* --- RMW for the bottom cell ---
            JSR     UPDATE_CELL_SUB
            RTS

HANDLE_4_CELL:
*            ; (ここに4セルにまたがる場合の処理を実装)
            RTS

****************************************************************
* Common Subroutines
****************************************************************
UPDATE_CELL_SUB:
* Entry: X = VRAM address, TEMP_A = Pattern to apply
            PSHA                ; Save pattern to apply on stack
            LDAA    ,X          ; Read current character code from VRAM
            JSR     DECODE_SUB  ; ACCA = current_pattern
            STAA    TEMP_B      ; Save current_pattern
            PULA                ; Restore pattern to apply into ACCA
            LDAB    P2X2_MODE
            CMPB    #$01
            BEQ     MODE_SET_SUB
            CMPB    #$00
            BEQ     MODE_CLR_SUB
            EORA    TEMP_B
            BRA     ENCODE_AND_WRITE
MODE_SET_SUB:
            ORAA    TEMP_B
            BRA     ENCODE_AND_WRITE
MODE_CLR_SUB:
            LDAB    TEMP_B
            COMA
            STAA    TEMP_A
            ANDB    TEMP_A
            TAB
ENCODE_AND_WRITE:
            JSR     ENCODE_SUB_ONLY
            STAA    ,X
            RTS

DECODE_SUB:
* Entry: ACCA = Character code | Return: ACCA = Cell pattern
            STAA    TEMP_A
            ASLA
            ADDA    TEMP_A
            ASLA
            ASLA
            SUBA    TEMP_A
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

****************************************************************
* Parameter Block for PSET2X2
****************************************************************
            ORG     $2400
P2X2_PARAMS:
P2X2_X      RMB     1       ; X-coordinate (0-63)
P2X2_Y      RMB     1       ; Y-coordinate (0-47)
P2X2_MODE   RMB     1       ; Plot mode ($00=Clear, $01=Set, $FF=Invert)
P2X2_PAT    RMB     1       ; 2x2 pattern to plot

            END