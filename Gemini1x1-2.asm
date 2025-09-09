****************************************************************
* MC6800 Semi-Graphics Dot Plot Routine (Final Working Version)
*
* Target: MC6800
* Assembler: as0
*
* This version corrects the final critical bug in the 16-bit
* address calculation initialization.
****************************************************************

* Equates
VRAM_START  EQU     $0100
SCREEN_W_CH EQU     32      ; Screen width in characters

            ORG     $2200

****************************************************************
* PSET - Plot a dot on the 64x48 screen
*
* Entry:
*   ACCA: X coordinate (0-63)
*   ACCB: Y coordinate (0-47)
*   X-Reg: Plot mode (0:Clear, 1:Set, -1:Invert)
****************************************************************
PSET        STX     TEMP_MODE   ; Save plot mode
            STAA    TEMP_X_COORD; Save X coordinate
            STAB    TEMP_Y_COORD; Save Y coordinate

* Calculate VRAM address: $0100 + (Y/2)*32 + (X/2)
* 1. Calculate Y_char = Y / 2 and X_char = X / 2
            LDAA    TEMP_Y_COORD
            LSRA                ; Y/2 -> ACCA
            STAA    TEMP_B      ; Store Y/2 for later
            
            LDAA    TEMP_X_COORD
            LSRA                ; X/2 -> ACCA
            STAA    TEMP_A      ; Store X/2 for later

* 2. Calculate offset = (Y/2) * 32 (CORRECTED INITIALIZATION)
            LDAA    TEMP_B      ; Load Y/2 into ACCA from its temporary storage
            STAA    TEMP_X_LO   ; Store as low byte of our 16-bit value
            LDAA    #0          ; Now, clear ACCA
            STAA    TEMP_X_HI   ; And store 0 as high byte
            
            LDAB    #5          ; Shift count
SHIFT_LOOP  ASL     TEMP_X_LO   ; --- Inline expansion of LSL16 ---
            ROL     TEMP_X_HI   ; Shift the 16-bit value left (x2)
            DECB
            BNE     SHIFT_LOOP  ; Repeat 5 times for a x32 multiplication

* 3. Add X/2 to the offset
            LDAA    TEMP_A      ; Load X/2
            ADDA    TEMP_X_LO   ; Add to low byte of offset
            STAA    TEMP_X_LO
            LDAA    #0
            ADCA    TEMP_X_HI   ; Add carry to high byte
            STAA    TEMP_X_HI

* 4. Add VRAM_START to the offset
            LDAA    #00
            ADDA    TEMP_X_LO
            STAA    TEMP_X_LO
            LDAA    #01
            ADCA    TEMP_X_HI
            STAA    TEMP_X_HI
            
            LDX     TEMP_X_HI   ; Load final address into X-Reg

* Get current character code from VRAM
            LDAA    ,X          ; Load current char code

* --- DECODE: (char_code * 11) & $0F ---
* Logic for val * (3 * 4 - 1), as per user instruction.
            STAA    TEMP_A      ; Save original char_code (val)
            ASLA                ; val * 2
            ADDA    TEMP_A      ; val * 3
            ASLA                ; (val * 3) * 2 = val * 6
            ASLA                ; (val * 6) * 2 = val * 12
            SUBA    TEMP_A      ; - val
            ANDA    #$0F        ; ACCA = pattern
            STAA    TEMP_B      ; Save pattern to TEMP_B for modification
* --- Determine which bit to modify ---
* This logic is now corrected according to the final instruction sheet.
* Physical Layout: 1(UL) 2(UR) / 3(LL) 4(LR)
* Logical Bit Assignment: 1->Bit1($02), 2->Bit3($08), 3->Bit0($01), 4->Bit2($04)
            LDAB    TEMP_Y_COORD
            LSRB                ; C = Y%2 (using B to preserve A)
            BCC     Y_IS_EVEN
* Y is odd (LL or LR) -> Physical dots 3 or 4
            LDAB    TEMP_X_COORD
            LSRB                ; C = X%2 (using B)
            BCC     X_IS_EVEN_Y_ODD ; X is even, Y is odd -> Physical dot 3 (LL)
            LDAA    #$04        ; X is odd, Y is odd -> Physical dot 4 (LR) -> Logical bit 2
            BRA     GOT_MASK
X_IS_EVEN_Y_ODD:
            LDAA    #$01        ; X is even, Y is odd -> Physical dot 3 (LL) -> Logical bit 0
            BRA     GOT_MASK
Y_IS_EVEN:
* Y is even (UL or UR) -> Physical dots 1 or 2
            LDAB    TEMP_X_COORD
            LSRB                ; C = X%2 (using B)
            BCC     X_IS_EVEN_Y_EVEN ; X is even, Y is even -> Physical dot 1 (UL)
            LDAA    #$08        ; X is odd, Y is even -> Physical dot 2 (UR) -> Logical bit 3
            BRA     GOT_MASK
X_IS_EVEN_Y_EVEN:
            LDAA    #$02        ; X is even, Y is even -> Physical dot 1 (UL) -> Logical bit 1
GOT_MASK:
* ACCA now holds the correct logical bit mask for the target dot

* Modify the bit pattern based on plot mode
            LDX     TEMP_MODE   ; Restore plot mode to X-Reg
            
            CPX     #0
            BEQ     MODE_CLEAR
            CPX     #1
            BEQ     MODE_SET
* Mode is -1 (invert)
            EORA    TEMP_B      ; Invert bit: ACCA = mask ^ pattern
            BRA     ENCODE
MODE_CLEAR:
            COMA                ; Invert mask in ACCA (ACCA = ~mask)
            STAA    TEMP_A      ; Save inverted mask
            LDAA    TEMP_B      ; Load original pattern into ACCA
            ANDA    TEMP_A      ; Clear bit: ACCA = pattern & [~mask]
            BRA     ENCODE
MODE_SET:
            ORAA    TEMP_B      ; Set bit: ACCA = mask | pattern

* --- ENCODE: (pattern * 3) & $0F ---
ENCODE:
            STAA    TEMP_A      ; Save new pattern to TEMP_A
            ASLA                ; ACCA = new_pattern * 2
            ADDA    TEMP_A      ; ACCA = (new_pattern * 2) + new_pattern = new_pattern * 3
            ANDA    #$0F        ; ACCA = new char code

* Store the new character code back to VRAM
            LDX     TEMP_X_HI   ; Restore VRAM address to X-Reg
            STAA    ,X          ; Store new char code

            RTS

* Dummy main loop to halt execution
START       BRA     START

* ===============================================================
*  RAM Area (Variables)
* ===============================================================
* This area is placed after all executable code to prevent overlap.
TEMP_X_HI   RMB     1       ; Temp for 16-bit calculations
TEMP_X_LO   RMB     1
TEMP_MODE   RMB     2       ; Temp for plot mode (16-bit)
TEMP_A      RMB     1       ; General purpose temp for ACCA
TEMP_B      RMB     1       ; General purpose temp for ACCB
TEMP_X_COORD RMB    1       ; Input X coordinate (0-63)
TEMP_Y_COORD RMB    1       ; Input Y coordinate (0-47)

            END     START

            ORG     $3B00
            LDAA    #10
            LDAB    #10
            LDX     #1
            JSR     PSET
END_TEST    BRA     END_TEST
