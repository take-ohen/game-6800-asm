;***************************************************************
; Main Game Program
;***************************************************************

; --- Include the graphics routines ---
; gemini4x4.asm will be assembled at the addresses specified
; within the file ($2200 for code, $2500 for RAM).
            include "gemini4x4.asm"
            include "keyscan.asm"
            include "sound_fx.asm"

;***************************************************************
; RAM Variable Definitions
;***************************************************************
            org     $3300       ; Main program's RAM area

SCORE       rmb     3           ; スコア (BCD 6桁)
MAIN_TEMP_X rmb     2           ; MAINルーチン用のXレジスタ一時退避領域
MAIN_TEMP_A rmb     1           ; Aレジスタの一時退避領域
MAIN_TEMP_STR_PTR rmb 2         ; 文字列ポインタの一時退避領域
PLAYER_X    rmb     1           ; 自機のX座標
PLAYER_Y    rmb     1           ; 自機のY座標

; --- Bullet Data ---
BULLET_STATUS rmb   1           ; 弾の状態 (0:非アクティブ, 1:アクティブ)
BULLET_X    rmb     1           ; 弾のX座標
BULLET_Y    rmb     1           ; 弾のY座標
; --- Enemy Data ---
ENEMY_STATUS rmb    1           ; 敵の状態 (0:非アクティブ, 1:アクティブ)
ENEMY_X     rmb     1           ; 敵のX座標
ENEMY_Y     rmb     1           ; 敵のY座標
ENEMY_DX    rmb     1           ; 敵のX方向の移動量 (-1:左, +1:右)

; --- Sound FX Parameters (Fixed Memory Location) ---
SND_PARAM_DUR   rmb 1           ; 音の長さ
SND_PARAM_PITCH rmb 1           ; 開始ピッチ
SND_PARAM_STEP  rmb 1           ; ピッチ変化量

; --- Sound FX Internal Variables ---
            ; sound_fx.asmで定義された変数がここに配置される
            ; (SND_SAMPLE_COUNTER, SND_DELAY_VAR, etc.)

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

; --- 1.5. Initialize and Draw Score Display ---
            ; スコア変数を0で初期化
            clr     SCORE
            clr     SCORE+1
            clr     SCORE+2
            ; "SCORE:"を描画
            ldx     #$0100+19   ; VRAMの右上あたり
            ldab    #6          ; 文字数
            stx     MAIN_TEMP_X ; JSRでXが破壊されるため退避
            ldx     #SCORE_TEXT
            jsr     DRAW_TEXT
            ldx     MAIN_TEMP_X ; Xを復帰
            ; スコアを初期描画
            jsr     DRAW_SCORE

; --- 2. Initialize Player Position ---
            ldaa    #30         ; 初期X座標
            staa    PLAYER_X
            ldaa    #40         ; 初期Y座標
            staa    PLAYER_Y

; --- 3.Initialze bullet Status
            ldaa    #0
            staa    BULLET_STATUS

; --- 4. Initialize Enemy Status ---
            ldaa    #0
            staa    ENEMY_STATUS
            staa    ENEMY_DX    ; ENEMY_DXも0で初期化

; --- 4. Draw Initial Player ---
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

;***************************************************************
; Game Loop
;***************************************************************

GMLOP:
; ===============================================================
; --- 1. 消去 (Erase) フェーズ ---
; ===============================================================
; --- 1.1. 古い自機を消去 ---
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

; --- 1.2. 古い弾を消去 ---
            ldaa    BULLET_STATUS
            beq     NO_BULLET_ERASE ; 弾が非アクティブならスキップ
            ldaa    #$00        ; 消去モード
            staa    PSET_MODE
            ldaa    #$03        ; 弾のパターン (%0011)
            staa    PSET_PAT1
            ldaa    BULLET_X
            staa    PSET_X
            ldaa    BULLET_Y
            staa    PSET_Y
            jsr     PSET2X2
NO_BULLET_ERASE:

; --- 1.3. 古い敵を消去 ---
            ldaa    ENEMY_STATUS
            beq     NO_ENEMY_ERASE      ; 敵が非アクティブならスキップ
            ldaa    ENEMY_X
            staa    PSET_X
            ldaa    ENEMY_Y
            staa    PSET_Y
            ldaa    #0                  ; 消去モード
            staa    PSET_MODE
            ldaa    #$FF                ; 消去パターン (全ビットを1に)
            staa    PSET_PAT1
            ldaa    #$FF
            staa    PSET_PAT2
            jsr     PSET4X4             ; 4x4で消去
NO_ENEMY_ERASE:

; ===============================================================
; --- 2. 更新 (Update) フェーズ ---
; ===============================================================
; --- 2.1. キー入力 ---
            jsr     KEYSCN
            staa    TEMP_KEY

; --- 2.2. 自機の位置を更新 ---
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
; --- 2.3. 弾の発射処理 ---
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
            ; --- 発射音のパラメータを設定し、再生 ---
            ldaa    #80             ; DURATION
            staa    SND_PARAM_DUR
            ldaa    #10             ; PITCH
            staa    SND_PARAM_PITCH
            ldaa    #240            ; PITCH_STEP
            staa    SND_PARAM_STEP
            jsr     PLAY_WAVE

NO_FIRE:
; --- 2.4. 弾の位置を更新 ---
            ldaa    BULLET_STATUS
            beq     NO_BULLET_UPDATE ; 弾が非アクティブならスキップ
            dec     BULLET_Y
            ldaa    BULLET_Y         ; Y座標をロード
            cmpa    #1               ; Y座標が1かチェック
            bne     NO_BULLET_UPDATE ; 1でなければ更新完了
            clr     BULLET_STATUS    ; 1に達したら非アクティブ化
NO_BULLET_UPDATE:
; --- 2.5. 敵の位置を更新 ---
            ldaa    ENEMY_STATUS
            beq     SPAWN_ENEMY     ; 敵が非アクティブなら出現処理へ

; --- 敵がアクティブな場合の処理 ---
UPDATE_ENEMY:
            ; Y座標を下に移動
            inc     ENEMY_Y
            ldaa    ENEMY_Y
            cmpa    #47             ; 画面下端かチェック
            bne     UPDATE_ENEMY_X
            ; 画面下端に到達したら消える
            clr     ENEMY_STATUS
            bra     NO_ENEMY_UPDATE ; このフレームではこれ以上更新しない

UPDATE_ENEMY_X: ; サインカーブを使ってX座標を計算
            ldaa    ENEMY_Y         ; Y座標をAレジスタにロード
            anda    #$1F            ; 32で割った余りを計算 (テーブルのインデックス)
            staa    LD_FROM_TBL+2   ;  ; A = SINE_TABLE[インデックス]
LD_FROM_TBL:
            ldaa    SINE_TABLE     
            adda    #30             ; 中心X座標(30)にオフセットを加算
            staa    ENEMY_X         ; 新しいX座標を保存
            bra     NO_ENEMY_UPDATE ; 敵の更新完了

SPAWN_ENEMY:
            ldaa    #1              ; 敵をアクティブに
            staa    ENEMY_STATUS
            ldaa    #30             ; 初期X座標 (中央)
            staa    ENEMY_X
            ldaa    #0              ; 初期Y座標 (上端)
            staa    ENEMY_Y
NO_ENEMY_UPDATE:

; ===============================================================
; --- 3. 衝突判定 (Collision Detection) フェーズ ---
; ===============================================================
; --- 3.1. 弾と敵の当たり判定 ---
            ldaa    BULLET_STATUS
            beq     NO_BULLET_COLLISION ; 弾が非アクティブならスキップ
            ldaa    ENEMY_STATUS
            beq     NO_BULLET_COLLISION ; 敵が非アクティブならスキップ

            ; 弾と敵が両方アクティブな場合のみ判定
            ldaa    BULLET_X
            suba    ENEMY_X
            cmpa    #1          ; X座標の差が1より大きいか？
            bgt     NO_BULLET_COLLISION
            cmpa    #-1         ; X座標の差が-1より小さいか？
            blt     NO_BULLET_COLLISION

            ldaa    BULLET_Y
            suba    ENEMY_Y
            cmpa    #1          ; Y座標の差が1より大きいか？
            bgt     NO_BULLET_COLLISION
            cmpa    #-1         ; Y座標の差が-1より小さいか？
            blt     NO_BULLET_COLLISION

            ; 命中！
            clr     BULLET_STATUS ; 弾を非アクティブに
            clr     ENEMY_STATUS  ; 敵を非アクティブに
            ; --- スコア加算 (100点) ---
            ; --- 爆発音のパラメータを設定し、再生 ---
            ldaa    #110             ; DURATION
            staa    SND_PARAM_DUR
            ldaa    #200            ; PITCH
            staa    SND_PARAM_PITCH
            ldaa    #160            ; PITCH_STEP
            staa    SND_PARAM_STEP
            jsr     PLAY_WAVE

            ldaa    SCORE+2         ; 下位2桁 (1の位, 10の位)
            adda    #$00            ; 変更なし
            staa    SCORE+2

            ldaa    SCORE+1         ; 中位2桁 (100の位, 1000の位)
            adda    #$01            ; 100の位に1を加算
            daa                     ; BCD補正
            staa    SCORE+1
            bcc     SCORE_UPDATED   ; 繰り上がりがなければ更新描画へ

            inc     SCORE           ; 10000の位に繰り上がりを反映

SCORE_UPDATED:
            jsr     DRAW_SCORE      ; スコア表示を更新

NO_BULLET_COLLISION:

; --- 3.2. 自機と敵の当たり判定 ---
            ldaa    ENEMY_STATUS
            beq     NO_PLAYER_COLLISION ; 敵が非アクティブならスキップ

            ldaa    PLAYER_X
            adda    #3          ; 自機の右端
            suba    ENEMY_X     ; 敵の左端との差
            blt     NO_PLAYER_COLLISION ; 自機が敵の完全に左なら衝突しない

            ldaa    ENEMY_X
            adda    #1          ; 敵の右端
            suba    PLAYER_X    ; 自機の左端との差
            blt     NO_PLAYER_COLLISION ; 敵が自機の完全に左なら衝突しない

            ; --- Y座標の判定 ---
            ldaa    PLAYER_Y
            adda    #3          ; 自機の下端
            suba    ENEMY_Y     ; 敵の上端との差
            blt     NO_PLAYER_COLLISION ; 自機が敵の完全に上なら衝突しない

            ldaa    ENEMY_Y
            adda    #1          ; 敵の下端
            suba    PLAYER_Y    ; 自機の上端との差
            blt     NO_PLAYER_COLLISION ; 敵が自機の完全に上なら衝突しない

            rts                 ; 衝突したらゲーム終了 (モニタに戻る)

NO_PLAYER_COLLISION:

; ===============================================================
; --- 3. 描画 (Draw) フェーズ ---
; ===============================================================
; --- 3.1. 新しい自機を描画 ---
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

; --- 3.2. 新しい弾を描画 ---
            ldaa    BULLET_STATUS
            beq     NO_BULLET_DRAW ; 弾が非アクティブならスキップ
            ldaa    #$01        ; 描画モード
            staa    PSET_MODE
            ldaa    #$03        ; 弾のパターン
            staa    PSET_PAT1
            ldaa    BULLET_X
            staa    PSET_X
            ldaa    BULLET_Y
            staa    PSET_Y
            jsr     PSET2X2
NO_BULLET_DRAW:

; --- 3.3. 新しい敵を描画 ---
            ldaa    ENEMY_STATUS
            beq     NO_ENEMY_DRAW
            ldaa    ENEMY_X
            staa    PSET_X
            ldaa    ENEMY_Y
            staa    PSET_Y
            ldaa    #$01        ; 描画モード (Set)
            staa    PSET_MODE
            ldaa    #ENEMY_PAT_R
            staa    PSET_PAT1
            ldaa    #ENEMY_PAT_L
            staa    PSET_PAT2
            jsr     PSET4X4     ; 4x4の敵パターンを描画
NO_ENEMY_DRAW:



; ===============================================================
; --- 4. ウェイト (Wait) ---
; ===============================================================
            ldx     #$1000      ; ウェイト時間調整用の値
WAIT_LOOP:
            dex
            bne     WAIT_LOOP

            bra     GMLOP

;***************************************************************
; Subroutines
;***************************************************************

; --- 文字列を描画するサブルーチン ---
; Entry: X  = 描画する文字列の開始アドレス
;        B  = 描画する文字数
;        MAIN_TEMP_X にはVRAMの描画開始アドレスが設定されていること
; Clobbers: A, B, X (MAIN_TEMP_X, MAIN_TEMP_A, MAIN_TEMP_STR_PTRも破壊)
DRAW_TEXT:
            stx     MAIN_TEMP_STR_PTR ; 文字列ポインタを保存
DRAW_TEXT_LOOP:
            ldx     MAIN_TEMP_STR_PTR ; 文字列ポインタを復帰
            ldaa    0,x             ; 文字列から1文字ロード
            staa    MAIN_TEMP_A     ; AレジスタをRAMに退避
            inx                     ; 文字列ポインタをインクリメント
            stx     MAIN_TEMP_STR_PTR ; 文字列ポインタを保存

            ldx     MAIN_TEMP_X     ; VRAMアドレスをXにロード
            ldaa    MAIN_TEMP_A     ; AレジスタをRAMから復帰
            staa    0,x             ; VRAMに描画
            inx                     ; VRAMアドレスをインクリメント
            stx     MAIN_TEMP_X     ; VRAMアドレスを保存

            decb
            bne     DRAW_TEXT_LOOP
            rts

; --- スコア表示を描画するサブルーチン ---
DRAW_SCORE:
            ldx     #$0100+26       ; スコア表示VRAMアドレス
            stx     MAIN_TEMP_STR_PTR ; VRAMポインタを一時保存
            ldx     #SCORE          ; スコア変数ポインタをXにセット
            ldab    #3              ; 3バイト(6桁)ループ

DRAW_SCORE_LOOP:
            ldaa    0,x             ; BCDデータをロード
            staa    MAIN_TEMP_A     ; BCDデータをRAMに退避
            inx                     ; 次のスコア変数のアドレスを指す
            stx     MAIN_TEMP_X     ; スコアポインタを一時退避

            ; 上位4ビット(左の桁)を描画
            ldaa    MAIN_TEMP_A     ; BCDデータをRAMから復帰
            lsra
            lsra
            lsra
            lsra
            oraa    #$30            ; ASCIIコードに変換
            ldx     MAIN_TEMP_STR_PTR ; VRAMポインタを復帰
            staa    0,x             ; VRAMに描画
            inx                     ; VRAMポインタをインクリメント
            stx     MAIN_TEMP_STR_PTR ; VRAMポインタを保存

            ; 下位4ビット(右の桁)を描画
            ldaa    MAIN_TEMP_A     ; BCDデータをRAMから復帰
            anda    #$0F
            oraa    #$30            ; ASCIIコードに変換
            ldx     MAIN_TEMP_STR_PTR ; VRAMポインタを復帰
            staa    0,x             ; VRAMに描画
            inx                     ; VRAMポインタをインクリメント
            stx     MAIN_TEMP_STR_PTR ; VRAMポインタを保存

            ldx     MAIN_TEMP_X     ; 退避していたスコアポインタを復帰
            decb
            bne     DRAW_SCORE_LOOP
            rts


;***************************************************************
; Data Tables
;***************************************************************
            org     $3400

; --- Sine Wave Table for Enemy Movement ---
; 32 steps, amplitude approx 12
SINE_TABLE:
            db    0,   2,   5,   7,   8,  10,  11,  12
            db   12,  12,  11,  10,   8,   7,   5,   2
            db    0,  -2,  -5,  -7,  -8, -10, -11, -12
            db  -12, -12, -11, -10,  -8,  -7,  -5,  -2

; --- Enemy Character Pattern ---
; 4x4 grid, top-half, inverted V shape
ENEMY_PAT_R     equ     %10010000  ; 敵パターンの右半分
ENEMY_PAT_L     equ     %01100000  ; 敵パターンの左半分

SCORE_TEXT:
            fcc "SCORE:"


            end
