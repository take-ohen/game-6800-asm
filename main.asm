;***************************************************************
; Main Game Program
;***************************************************************

; --- Include the graphics routines ---
; gemini4x4.asm will be assembled at the addresses specified
; within the file ($2200 for code, $2500 for RAM).
            include "gemini4x4.asm"
            include "keyscan.asm"

;***************************************************************
; RAM Variable Definitions
;***************************************************************
            org     $3100       ; Main program's RAM area

PLAYER_X    rmb     1           ; 自機のX座標
PLAYER_Y    rmb     1           ; 自機のY座標

; --- Bullet Data ---
BULLET_STATUS rmb   1           ; 弾の状態 (0:非アクティブ, 1:アクティブ)
BULLET_X    rmb     1           ; 弾のX座標
BULLET_Y    rmb     1           ; 弾のY座標

;***************************************************************
; Program Entry Point
; Main Program Code
;***************************************************************
            org     $3000       ; Main program's entry point
MAIN:
; --- 1. Clear VRAM ---
            ldx     #$0100      ; VRAM start address
            clra
CLRLOP:
            staa    0,x
            inx
            cpx     #$0400      ; VRAM end address + 1
            bne     CLRLOP

; --- 2. Initialize Player Position ---
            ldaa    #30         ; 初期X座標
            staa    PLAYER_X
            ldaa    #40         ; 初期Y座標
            staa    PLAYER_Y

; --- 3.Initialze bullet Status
            ldaa    #0
            staa    BULLET_STATUS

;***************************************************************
; Game Loop
;***************************************************************

GMLOP:
; --- 2. Update Bullet ---
            ldaa    BULLET_STATUS
            beq     NO_BULLET_UPDATE ; 弾が非アクティブならスキップ

; --- 2.1. Erase bullet at old position ---
            ldaa    #$00        ; 消去モード
            staa    PSET_MODE
            ldaa    #$03        ; 弾のパターン (%0011)
            staa    PSET_PAT1
            ldaa    BULLET_X
            staa    PSET_X
            ldaa    BULLET_Y
            staa    PSET_Y
            jsr     PSET2X2

; --- 2.2. Move bullet up ---
            dec     BULLET_Y

; --- 2.3. Check if bullet is off-screen ---
            ldaa    BULLET_Y
            cmpa    #0          ; Y座標が0になったか？ (画面上端)
            bne     DRAW_BULLET ; 0でなければ描画へ
            clr     BULLET_STATUS ; 0なら弾を非アクティブにする
            bra     NO_BULLET_UPDATE

; --- 2.4. Draw bullet at new position ---
DRAW_BULLET:
            ldaa    BULLET_Y
            staa    PSET_Y
            ldaa    #$01        ; 描画モード
            staa    PSET_MODE
            ; PSET_PAT1, PSET_X は前の処理から設定済み
            jsr     PSET2X2

NO_BULLET_UPDATE:
; --- 1. Draw Player at current position ---
            ldaa    PLAYER_X    ; 自機のX座標をPSET_Xに設定
            staa    PSET_X
            ldaa    PLAYER_Y    ; 自機のY座標をPSET_Yに設定
            staa    PSET_Y
            ldaa    #$01        ; 描画モード (Set)
            staa    PSET_MODE
            ldaa    #%01100010  ; 自機パターンの右半分 (正しいパターン)
            staa    PSET_PAT1
            ldaa    #%10011000  ; 自機パターンの左半分 (正しいパターン)
            staa    PSET_PAT2
            jsr     PSET4X4     ; 自機を描画

            jsr     KEYSCN
            staa    TEMP_KEY

; --- 3. Erase Player at old position ---
            ldaa    PLAYER_X
            staa    PSET_X
            ldaa    PLAYER_Y
            staa    PSET_Y
            ldaa    #$00        ; 消去モード (Clear)
            staa    PSET_MODE
            ldaa    #$FF        ; 消去パターン (全ビットを1に)
            staa    PSET_PAT1
            ldaa    #$FF
            staa    PSET_PAT2
            jsr     PSET4X4     ; 古い自機を消去

; --- 4. Update Player Position ---
            ldaa    TEMP_KEY    ; 左キーの処理
            bita    #KEYS_LEFT
            beq     NO_LEFT
            ldaa    PLAYER_X    ; X座標をロード
            cmpa    #0          ; 画面左端(0)かチェック
            beq     NO_LEFT     ; 左端なら移動しない
            dec     PLAYER_X    ; X座標をデクリメント

NO_LEFT:
            ldaa    TEMP_KEY    ; 右キーの処理
            bita    #KEYS_RIGHT
            beq     NO_RIGHT    ; 押されていなければスキップ
            ldaa    PLAYER_X    ; X座標をロード
            cmpa    #60         ; 画面右端(63 - 4 + 1)かチェック
            bge     NO_RIGHT    ; 右端以上なら移動しない
            inc     PLAYER_X    ; X座標をインクリメント

NO_RIGHT:
; --- 4.5. Fire Bullet ---
            ldaa    TEMP_KEY
            bita    #KEYS_BUTTON0
            beq     NO_FIRE     ; 発射ボタンが押されていなければスキップ

            ldaa    BULLET_STATUS
            cmpa    #0          ; 弾はすでに発射されているか？
            bne     NO_FIRE     ; はい、なので新たな弾は発射しない

            ldaa    #1          ; 弾の状態をアクティブにする
            staa    BULLET_STATUS
            ldaa    PLAYER_X    ; 弾の初期X座標をセット (自機の中央)
            adda    #1
            staa    BULLET_X
            ldaa    PLAYER_Y    ; 弾の初期Y座標をセット
            staa    BULLET_Y
NO_FIRE:
; --- 5. Draw Player at new position ---
            ldaa    PLAYER_X    ; 自機のX座標をPSET_Xに設定
            staa    PSET_X
            ldaa    PLAYER_Y    ; 自機のY座標をPSET_Yに設定
            staa    PSET_Y 
            ldaa    #$01        ; 描画モード (Set)
            staa    PSET_MODE
            ldaa    #%01100010  ; 自機パターンの右半分 (正しいパターン)
            staa    PSET_PAT1
            ldaa    #%10011000  ; 自機パターンの左半分 (正しいパターン)
            staa    PSET_PAT2
            jsr     PSET4X4     ; 自機を描画

            bra     GMLOP

            end
