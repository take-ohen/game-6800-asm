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
            org     $3800       ; Main program's RAM area

SCORE       rmb     3           ; スコア (BCD 6桁)
MAIN_TEMP_X rmb     2           ; MAINルーチン用のXレジスタ一時退避領域
MAIN_TEMP_A rmb     1           ; Aレジスタの一時退避領域
MAIN_TEMP_B rmb     1           ; Aレジスタの一時退避領域
MAIN_TEMP_STR_PTR rmb 2         ; 文字列ポインタの一時退避領域
PLAYER_X    rmb     1           ; 自機のX座標
PLAYER_Y    rmb     1           ; 自機のY座標

; --- Bullet Data ---
BULLET_STATUS rmb   1           ; 弾の状態 (0:非アクティブ, 1:アクティブ)
BULLET_X    rmb     1           ; 弾のX座標
BULLET_Y    rmb     1           ; 弾のY座標
SPAWN_CNTR  rmb    1           ; 敵の出現タイミングを制御するカウンタ

; --- New Enemy Array Data Structure (for refactoring) ---
; --- Enemy Data Structure Definition (Offsets) ---
ENEMY_S_TYPE    equ 0           ; 種類
ENEMY_S_SIZE    equ 1           ; 大きさ
ENEMY_S_STATUS  equ 2           ; 現在の状態
ENEMY_S_TIMER   equ 3           ; 状態管理用タイマー
ENEMY_S_X       equ 4           ; X座標
ENEMY_S_Y       equ 5           ; Y座標
ENEMY_S_DX      equ 6           ; X方向の移動量
ENEMY_S_RESERV  equ 7           ; 予備
ENEMY_STRUCT_SIZE equ 8         ; 敵1体あたりのバイト数

; (注: ROM領域の$3400とかぶらないように、敵配列はRAMの$3500に配置する)
            org     $3500       ; Align enemy array to a page boundary
MAX_ENEMIES     equ     4           ; 最大の敵の数
ENEMY_ARRAY     rmb     MAX_ENEMIES * ENEMY_STRUCT_SIZE

            org     $3800 + 40  ; ロケーションカウンタを元の位置の近くに戻す

; --- Enemy State Constants ---
ENEMY_STATE_INACTIVE  equ 0     ; 非アクティブ
ENEMY_STATE_ENTERING  equ 1     ; 登場中
ENEMY_STATE_WAITING   equ 2     ; 待機中
ENEMY_STATE_ATTACKING equ 3     ; 攻撃中

; --- Enemy Type Constants ---
ENEMY_TYPE_SCOUT    equ 0       ; 偵察タイプ (サインカーブ降下)
ENEMY_TYPE_FIGHTER  equ 1       ; 戦闘タイプ (待機＆攻撃)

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
            ldx     #$0100+19   ; VRAMの右上あたり (VRAMアドレスは変更なし)
            ldab    #6          ; 文字数
            stx     MAIN_TEMP_X ; ($3803) JSRでXが破壊されるため退避
            ldx     #SCORE_TEXT
            jsr     DRAW_TEXT
            ldx     MAIN_TEMP_X ; ($3803) Xを復帰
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
            ldaa    #10
            staa    SPAWN_CNTR  ; 出現カウンタを初期化

; --- 4.1. Initialize New Enemy Array ---
            ldx     #ENEMY_ARRAY
            ldab    #MAX_ENEMIES * ENEMY_STRUCT_SIZE
INIT_ENEMY_ARRAY_LOOP:
            clr     0,x
            inx
            decb
            bne     INIT_ENEMY_ARRAY_LOOP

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
            ldx     #ENEMY_ARRAY
            ldab    #MAX_ENEMIES
ERASE_ENEMY_LOOP:
            stab    MAIN_TEMP_B
            stx     MAIN_TEMP_X
            ldaa    ENEMY_S_STATUS,x
            beq     NEXT_ENEMY_ERASE    ; 敵が非アクティブならスキップ

            ldaa    ENEMY_S_X,x
            staa    PSET_X
            ldaa    ENEMY_S_Y,x
            staa    PSET_Y
            ldaa    #0                  ; 消去モード
            staa    PSET_MODE
            ldaa    #$FF                ; 消去パターン (全ビットを1に)
            staa    PSET_PAT1
            ldaa    #$FF
            staa    PSET_PAT2
            jsr     PSET4X4             ; 4x4で消去

NEXT_ENEMY_ERASE:
            ; M6800 equivalent: Add ENEMY_STRUCT_SIZE to X register manually
            ldab    MAIN_TEMP_B
            ldx     MAIN_TEMP_X
            inx
            inx
            inx
            inx
            inx
            inx
            inx
            inx
            decb
            bne     ERASE_ENEMY_LOOP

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
            ldx     #ENEMY_ARRAY
            ldab    #MAX_ENEMIES
UPDATE_ENEMY_LOOP:
            ldaa    ENEMY_S_STATUS,x
            beq     NEXT_ENEMY_UPDATE   ; 非アクティブならスキップ

            ; --- 敵がアクティブな場合の処理 (現在はSCOUTタイプのみ) ---
            ; Y座標を下に移動
            inc     ENEMY_S_Y,x
            ldaa    ENEMY_S_Y,x
            cmpa    #47             ; 画面下端かチェック
            bne     UPDATE_ENEMY_X_CALC
            ; 画面下端に到達したら消える
            clr     ENEMY_S_STATUS,x
            bra     NEXT_ENEMY_UPDATE ; この敵の更新は完了

UPDATE_ENEMY_X_CALC: ; サインカーブを使ってX座標を計算
            ldaa    ENEMY_S_Y,x     ; Y座標をAレジスタにロード
            anda    #$1F            ; 32で割った余りを計算 (テーブルのインデックス)
            staa    LD_FROM_SINE_TBL+2 ; 自己書き換え: 命令のオペランドをインデックスで上書き
LD_FROM_SINE_TBL:
            ldaa    SINE_TABLE      ; この命令が ldaa SINE_TABLE+index に書き換わる

            adda    #30             ; 中心X座標(30)にオフセットを加算
            staa    ENEMY_S_X,x     ; 新しいX座標を保存

NEXT_ENEMY_UPDATE:
            ; M6800 equivalent: Add ENEMY_STRUCT_SIZE to X register manually
            inx
            inx
            inx
            inx
            inx
            inx
            inx
            inx
            decb
            bne     UPDATE_ENEMY_LOOP

; --- 敵の出現制御 (更新ループの後に行う) ---
            dec     SPAWN_CNTR
            bne     NO_SPAWN_CALL
            ldaa    #10             ; 10フレームごとに出現を試みる
            staa    SPAWN_CNTR
            jsr     SPAWN_ENEMY
NO_SPAWN_CALL:

; ===============================================================
; --- 3. 衝突判定 (Collision Detection) フェーズ ---
; ===============================================================
; --- 3.1. 弾と敵の当たり判定 ---
            ldaa    BULLET_STATUS
            beq     NO_BULLET_COLLISION_LOOP ; 弾が非アクティブならスキップ

            ; --- 弾がアクティブな場合、全ての敵との当たり判定ループを開始 ---
            ldx     #ENEMY_ARRAY
            ldab    #MAX_ENEMIES
BULLET_COLLISION_LOOP:
            stab    MAIN_TEMP_B
            stx     MAIN_TEMP_X
            ldaa    ENEMY_S_STATUS,x
            beq     NEXT_ENEMY_COLLISION ; 敵が非アクティブなら次へ

            ; --- X座標の当たり判定 (弾:2x2, 敵:4x4) ---
            ; 条件: (BULLET_X + 1 >= ENEMY_X) AND (ENEMY_X + 3 >= BULLET_X)
            ldaa    BULLET_X
            adda    #1                  ; 弾の右端
            suba    ENEMY_S_X,x         ; - 敵の左端
            blt     NEXT_ENEMY_COLLISION ; 弾が敵の完全に左なら衝突しない

            ldaa    ENEMY_S_X,x
            adda    #3                  ; 敵の右端
            suba    BULLET_X            ; - 弾の左端
            blt     NEXT_ENEMY_COLLISION ; 敵が弾の完全に左なら衝突しない

            ; --- Y座標の当たり判定 ---
            ; 条件: (BULLET_Y + 1 >= ENEMY_Y) AND (ENEMY_Y + 3 >= BULLET_Y)
            ldaa    BULLET_Y
            adda    #1                  ; 弾の下端
            suba    ENEMY_S_Y,x         ; - 敵の上端
            blt     NEXT_ENEMY_COLLISION ; 弾が敵の完全に上なら衝突しない

            ldaa    ENEMY_S_Y,x
            adda    #3                  ; 敵の下端
            suba    BULLET_Y            ; - 弾の上端
            blt     NEXT_ENEMY_COLLISION ; 敵が弾の完全に上なら衝突しない

            ; 命中！
            clr     BULLET_STATUS ; 弾を非アクティブに
            clr     ENEMY_S_STATUS,x  ; 敵を非アクティブに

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
            bra     NO_BULLET_COLLISION_LOOP ; 命中したので、このフレームでの他の敵との判定は不要

NEXT_ENEMY_COLLISION:
            ; M6800 equivalent: Add ENEMY_STRUCT_SIZE to X register manually
            ldab    MAIN_TEMP_B
            ldx     MAIN_TEMP_X
            inx
            inx
            inx
            inx
            inx
            inx
            inx
            inx
            decb
            bne     BULLET_COLLISION_LOOP

NO_BULLET_COLLISION_LOOP:

; --- 3.2. 自機と敵の当たり判定 ---
            ldx     #ENEMY_ARRAY
            ldab    #MAX_ENEMIES
PLAYER_COLLISION_LOOP:
            ldaa    ENEMY_S_STATUS,x
            beq     NEXT_PLAYER_COLLISION ; 敵が非アクティブなら次へ

            ; --- X座標の当たり判定 (自機:4x4, 敵:4x4) ---
            ; 条件: (PLAYER_X + 3 >= ENEMY_X) AND (ENEMY_X + 3 >= PLAYER_X)
            ldaa    PLAYER_X
            adda    #3                      ; 自機の右端
            suba    ENEMY_S_X,x             ; - 敵の左端
            blt     NEXT_PLAYER_COLLISION   ; 自機が敵の完全に左なら衝突しない

            ldaa    ENEMY_S_X,x
            adda    #3                      ; 敵の右端
            suba    PLAYER_X                ; - 自機の左端
            blt     NEXT_PLAYER_COLLISION   ; 敵が自機の完全に左なら衝突しない

            ; --- Y座標の当たり判定 ---
            ; 条件: (PLAYER_Y + 3 >= ENEMY_Y) AND (ENEMY_Y + 3 >= PLAYER_Y)
            ldaa    PLAYER_Y
            adda    #3                      ; 自機の下端
            suba    ENEMY_S_Y,x             ; - 敵の上端
            blt     NEXT_PLAYER_COLLISION   ; 自機が敵の完全に上なら衝突しない

            ldaa    ENEMY_S_Y,x
            adda    #3                      ; 敵の下端
            suba    PLAYER_Y                ; - 自機の上端
            blt     NEXT_PLAYER_COLLISION   ; 敵が自機の完全に上なら衝突しない

            rts                 ; 衝突したらゲーム終了 (モニタに戻る)

NEXT_PLAYER_COLLISION:
            inx
            inx
            inx
            inx
            inx
            inx
            inx
            inx
            decb
            bne     PLAYER_COLLISION_LOOP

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
            ldx     #ENEMY_ARRAY
            ldab    #MAX_ENEMIES
DRAW_ENEMY_LOOP:
            stab    MAIN_TEMP_B
            stx     MAIN_TEMP_X
            ldaa    ENEMY_S_STATUS,x
            beq     NEXT_ENEMY_DRAW     ; 敵が非アクティブならスキップ

            ldaa    ENEMY_S_X,x
            staa    PSET_X
            ldaa    ENEMY_S_Y,x
            staa    PSET_Y
            ldaa    #$01        ; 描画モード (Set)
            staa    PSET_MODE
            ldaa    #ENEMY_PAT_R
            staa    PSET_PAT1
            ldaa    #ENEMY_PAT_L
            staa    PSET_PAT2
            jsr     PSET4X4     ; 4x4の敵パターンを描画

NEXT_ENEMY_DRAW:
            ldab    MAIN_TEMP_B
            ldx     MAIN_TEMP_X
            inx
            inx
            inx
            inx
            inx
            inx
            inx
            inx
            decb
            bne     DRAW_ENEMY_LOOP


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

; --- 敵を一体出現させるサブルーチン ---
; ENEMY_ARRAYの空きスロットを探し、敵データを初期化する
; Clobbers: A, B, X
SPAWN_ENEMY:
            ldx     #ENEMY_ARRAY
            ldab    #MAX_ENEMIES
SPAWN_LOOP:
            ldaa    ENEMY_S_STATUS,x
            beq     FOUND_SLOT      ; ステータスが0 (INACTIVE) なら空きスロット
            ; leax ENEMY_STRUCT_SIZE,x (This is a 6809 instruction)
            ; M6800 equivalent: Add ENEMY_STRUCT_SIZE to X register manually
            inx
            inx
            inx
            inx
            inx
            inx
            inx
            inx
            decb
            bne     SPAWN_LOOP
            rts                     ; 空きスロットがなければ終了

FOUND_SLOT:
            ; --- 敵データを初期化 ---
            ldaa    #ENEMY_TYPE_SCOUT
            staa    ENEMY_S_TYPE,x
            ldaa    #4  ; 4x4 size
            staa    ENEMY_S_SIZE,x
            ldaa    #ENEMY_STATE_ENTERING ; 状態を「登場中」に
            staa    ENEMY_S_STATUS,x
            ldaa    #30 ; 初期X座標
            staa    ENEMY_S_X,x
            ldaa    #2  ; 初期Y座標
            staa    ENEMY_S_Y,x
            rts

;***************************************************************
; Data Tables
;***************************************************************
            org     $3600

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
