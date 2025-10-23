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
            org     $3900       ; Main program's RAM area

SCORE       rmb     3           ; スコア (BCD 6桁)
MAIN_TEMP_X rmb     2           ; MAINルーチン用のXレジスタ一時退避領域
MAIN_TEMP_A rmb     1           ; Aレジスタの一時退避領域
MAIN_TEMP_B rmb     1           ; Aレジスタの一時退避領域
MAIN_TEMP_STR_PTR rmb 2         ; 文字列ポインタの一時退避領域

; --- Speed Control Counters ---
PLAYER_UPDATE_PERIOD    rmb 1   ; 自機更新の周期
PLAYER_UPDATE_COUNTER   rmb 1   ; 自機更新のカウンタ
BULLET_UPDATE_PERIOD    rmb 1   ; 弾更新の周期
BULLET_UPDATE_COUNTER   rmb 1   ; 弾更新のカウンタ
ENEMY_UPDATE_PERIOD     rmb 1   ; 敵更新の周期
ENEMY_UPDATE_COUNTER    rmb 1   ; 敵更新のカウンタ
SPAWN_UPDATE_PERIOD     rmb 1   ; 敵出現処理の周期
SPAWN_UPDATE_COUNTER    rmb 1   ; 敵出現処理のカウンタ

PLAYER_X    rmb     1           ; 自機のX座標
PLAYER_Y    rmb     1           ; 自機のY座標
PLAYER_LIVES rmb    1           ; プレイヤーの残機

; --- Bullet Data ---
BULLET_STATUS rmb   1           ; 弾の状態 (0:非アクティブ, 1:アクティブ)
BULLET_X    rmb     1           ; 弾のX座標
BULLET_Y    rmb     1           ; 弾のY座標
SPAWN_CNTR  rmb    1           ; 敵の出現タイミングを制御するカウンタ
WAVE_TABLE_PTR rmb 2            ; ウェーブテーブルの現在位置を指すポインタ

; --- データ駆動型AI用 敵データ構造体定義 (オフセット) ---
ENEMY_S_STATUS      equ 0       ; 状態 (0:非アクティブ, 1:アクティブ)
ENEMY_S_X           equ 1       ; X座標
ENEMY_S_Y           equ 2       ; Y座標
ENEMY_S_PATH_PTR    equ 3       ; 現在実行中の移動パステーブルのアドレス (2バイト)
ENEMY_S_PATH_TIMER  equ 5       ; 現在の移動ベクトルの持続フレーム数 (または速度調整タイマー)
ENEMY_S_VEL_X       equ 6       ; X方向の速度 (慣性モデル用)
ENEMY_S_VEL_Y       equ 7       ; Y方向の速度 (慣性モデル用)
ENEMY_S_FIRE_INTERVAL equ 8     ; 弾の発射間隔
ENEMY_S_ACCEL       equ 9       ; 追尾時の加速度
ENEMY_S_FIRE_TIMER  equ 10      ; 弾の発射間隔用タイマー
ENEMY_S_BULLET_STATUS equ 11    ; 敵の弾の状態 (0:非アクティブ, 1:アクティブ)
ENEMY_S_BULLET_X    equ 12      ; 敵の弾のX座標
ENEMY_S_BULLET_Y    equ 13      ; 敵の弾のY座標
ENEMY_S_PAT_R       equ 14      ; 描画パターン右
ENEMY_S_PAT_L       equ 15      ; 描画パターン左
ENEMY_S_SCORE       equ 16      ; スコア (BCD形式)
ENEMY_STRUCT_SIZE   equ 17      ; 敵1体あたりのバイト数

; --- 新しい敵種別定義データのオフセット ---
ENEMY_TYPE_T_PATH_PTR equ 0     ; 移動パスのアドレス (2バイト)
ENEMY_TYPE_T_PAT_R  equ 2       ; 描画パターン右
ENEMY_TYPE_T_PAT_L  equ 3       ; 描画パターン左
ENEMY_TYPE_T_SCORE  equ 4       ; スコア (BCD)
ENEMY_TYPE_T_FIRE_INT equ 5     ; 発射間隔
ENEMY_TYPE_T_SIZE   equ 6       ; 1エントリのバイト数

; --- 新しいWave Table構造の定義 (オフセット) ---
WAVE_T_INIT_X   equ 0           ; 初期X座標
WAVE_T_PATH_PTR equ 1           ; 適用する移動パスのアドレス (2バイト)
WAVE_T_DELAY    equ 3           ; 次の敵までの待機時間
WAVE_T_FIRE_RATE equ 4          ; 弾の発射間隔 (0なら撃たない)
WAVE_T_SIZE     equ 5           ; 1エントリのバイト数

; (注: ROM領域の$3400とかぶらないように、敵配列はRAMの$3900に配置する)
            org     $3A00       ; Align enemy array to a page boundary
MAX_ENEMIES     equ     6           ; 最大の敵の数
ENEMY_ARRAY     rmb     MAX_ENEMIES * ENEMY_STRUCT_SIZE

            org     $3900 + 50  ; ロケーションカウンタを元の位置の近くに戻す

; --- Enemy State Constants ---
ENEMY_STATE_INACTIVE  equ 0     ; 非アクティブ
ENEMY_STATE_ACTIVE    equ 1     ; アクティブ (パス実行中)
ENEMY_STATE_TRACKING  equ 2     ; アクティブ (プレイヤー追尾中)

; --- 移動パステーブル用コマンド定義 ---
PATH_END            equ $80     ; パスの終端。敵を非アクティブにする
PATH_TRACK_PLAYER   equ $81     ; プレイヤー追尾モード開始。次に速度パラメータ(1バイト)が続く
PATH_LOOP           equ $82     ; ループ。次にジャンプ先アドレス(2バイト)が続く

; (注: 敵タイプはWAVEテーブルから削除され、パスによって挙動が決定される)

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
PROGRAM_LOOP:
            jsr     TITLE_SCREEN
            jsr     MAIN
            bra     PROGRAM_LOOP

;***************************************************************
; Main Game Subroutine
;***************************************************************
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

; --- 1.6. Initialize and Draw Player Lives ---
            ldaa    #3
            staa    PLAYER_LIVES
            jsr     DRAW_LIVES

; --- 2. Initialize Player Position ---
            ldaa    #30         ; 初期X座標
            staa    PLAYER_X
            ldaa    #40         ; 初期Y座標
            staa    PLAYER_Y

; --- 3.Initialze bullet Status
            ldaa    #0
            staa    BULLET_STATUS

; --- 3.5. Initialize Speed Control Counters ---
            ; 自機更新: 毎フレーム
            ldaa    #2
            staa    PLAYER_UPDATE_PERIOD
            staa    PLAYER_UPDATE_COUNTER

            ; 弾更新: 毎フレーム
            ldaa    #1
            staa    BULLET_UPDATE_PERIOD
            staa    BULLET_UPDATE_COUNTER

            ; 敵更新: 2フレームに1回
            ldaa    #2
            staa    ENEMY_UPDATE_PERIOD
            staa    ENEMY_UPDATE_COUNTER

            ; 敵出現処理: 毎フレーム (SPAWN_CNTRとは別)
            ldaa    #2
            staa    SPAWN_UPDATE_PERIOD
            staa    SPAWN_UPDATE_COUNTER

; --- 4. Initialize Enemy Status ---
            ldaa    #10
            staa    SPAWN_CNTR  ; 出現カウンタを初期化

; --- 4.1. Initialize Wave System ---
            ldx     #WAVE_TABLE
            stx     WAVE_TABLE_PTR

; --- 4.2. Initialize New Enemy Array ---
            ldx     #ENEMY_ARRAY
            ldab    #MAX_ENEMIES * ENEMY_STRUCT_SIZE
INIT_ENEMY_ARRAY_LOOP:
            clr     0,x
            inx
            decb
            bne     INIT_ENEMY_ARRAY_LOOP

; --- 5. Draw Initial Player ---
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
            ldaa    MAIN_TEMP_X+1
            adda    #ENEMY_STRUCT_SIZE
            staa    MAIN_TEMP_X+1
            ldx     MAIN_TEMP_X
            decb
            bne     ERASE_ENEMY_LOOP

; --- 1.4. 古い敵弾を消去 ---
            ldx     #ENEMY_ARRAY
            ldab    #MAX_ENEMIES
ERASE_ENEMY_BULLET_LOOP:
            stab    MAIN_TEMP_B
            stx     MAIN_TEMP_X
            ldaa    ENEMY_S_BULLET_STATUS,x
            beq     NEXT_ENEMY_BULLET_ERASE ; 弾が非アクティブならスキップ

            ldaa    #$00        ; 消去モード (Clear)
            staa    PSET_MODE
            ldaa    #$03        ; 弾のパターン (%0011)
            staa    PSET_PAT1
            ldaa    ENEMY_S_BULLET_X,x
            staa    PSET_X
            ldaa    ENEMY_S_BULLET_Y,x
            staa    PSET_Y
            jsr     PSET2X2

NEXT_ENEMY_BULLET_ERASE:
            ldab    MAIN_TEMP_B
            ldaa    MAIN_TEMP_X+1
            adda    #ENEMY_STRUCT_SIZE
            staa    MAIN_TEMP_X+1
            ldx     MAIN_TEMP_X
            decb
            bne     ERASE_ENEMY_BULLET_LOOP

; ===============================================================
; --- 2. 更新 (Update) フェーズ ---
; ===============================================================
; --- 2.1. キー入力 ---
            jsr     KEYSCN
            staa    TEMP_KEY

; --- 2.2. 自機の位置を更新 ---
            dec     PLAYER_UPDATE_COUNTER
            bne     SKIP_PLAYER_UPDATE
            ldaa    PLAYER_UPDATE_PERIOD
            staa    PLAYER_UPDATE_COUNTER

            ; --- カウンタが0になったので、キー入力に基づいて位置を更新 ---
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
SKIP_PLAYER_UPDATE:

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
            dec     BULLET_UPDATE_COUNTER
            bne     SKIP_BULLET_UPDATE
            ldaa    BULLET_UPDATE_PERIOD
            staa    BULLET_UPDATE_COUNTER

            ldaa    BULLET_STATUS
            beq     NO_BULLET_UPDATE ; 弾が非アクティブならスキップ
            dec     BULLET_Y
            ldaa    BULLET_Y         ; Y座標をロード
            cmpa    #1               ; Y座標が1かチェック
            bne     NO_BULLET_UPDATE ; 1でなければ更新完了
            clr     BULLET_STATUS    ; 1に達したら非アクティブ化            
NO_BULLET_UPDATE:
SKIP_BULLET_UPDATE:

; --- 2.5. 敵の位置を更新 ---
            dec     ENEMY_UPDATE_COUNTER
            bne     SKIP_ENEMY_UPDATE
            ldaa    ENEMY_UPDATE_PERIOD
            staa    ENEMY_UPDATE_COUNTER

            ldx     #ENEMY_ARRAY
            ldab    #MAX_ENEMIES
UPDATE_ENEMY_LOOP:
            stx     MAIN_TEMP_X
            stab    MAIN_TEMP_B
            ldaa    ENEMY_S_STATUS,x
            beq     NEXT_ENEMY_UPDATE       ; 非アクティブならスキップ

            ; --- 新しい汎用AIサブルーチンを呼び出す ---
            jsr     UPDATE_ENEMY_AI

NEXT_ENEMY_UPDATE:
            ; M6800 equivalent: Add ENEMY_STRUCT_SIZE to X register manually
            ldab    MAIN_TEMP_B
            ldaa    MAIN_TEMP_X+1
            adda    #ENEMY_STRUCT_SIZE
            staa    MAIN_TEMP_X+1
            ldx     MAIN_TEMP_X
            decb
            bne     UPDATE_ENEMY_LOOP

SKIP_ENEMY_UPDATE:

; --- 2.6. 敵弾の位置を更新 ---
            ; (敵の更新頻度に合わせる)
            ldx     #ENEMY_ARRAY
            ldab    #MAX_ENEMIES
UPDATE_ENEMY_BULLET_LOOP:
;            stab    MAIN_TEMP_B
            stx     MAIN_TEMP_X
            ldaa    ENEMY_S_BULLET_STATUS,x
            beq     NEXT_ENEMY_BULLET_UPDATE ; 弾が非アクティブならスキップ

            inc     ENEMY_S_BULLET_Y,x  ; Y座標を下に移動
            ldaa    ENEMY_S_BULLET_Y,x
            cmpa    #47                 ; 画面下端かチェック
            blt     NEXT_ENEMY_BULLET_UPDATE ; 画面内なら更新完了
            clr     ENEMY_S_BULLET_STATUS,x  ; 画面外に出たら非アクティブ化

NEXT_ENEMY_BULLET_UPDATE:
;            ldab    MAIN_TEMP_B
;           ldx     MAIN_TEMP_X
            ldaa    MAIN_TEMP_X+1
            adda    #ENEMY_STRUCT_SIZE
            staa    MAIN_TEMP_X+1
            ldx     MAIN_TEMP_X
            decb
            bne     UPDATE_ENEMY_BULLET_LOOP

; --- 敵の出現制御 (更新ループの後に行う) ---
            dec     SPAWN_UPDATE_COUNTER
            bne     SKIP_SPAWN_CALL
            ldaa    SPAWN_UPDATE_PERIOD
            staa    SPAWN_UPDATE_COUNTER

            dec     SPAWN_CNTR
            bne     NO_SPAWN_CALL   ; カウンタが0でなければ何もしない
            ; カウンタが0になったら、ウェーブテーブルに従って敵の出現を試みる
            jsr     SPAWN_ENEMY
NO_SPAWN_CALL:
SKIP_SPAWN_CALL:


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

            ; --- X座標の当たり判定 (弾:幅1, 敵:幅4) ---
            ; 条件: (BULLET_X + 0 >= ENEMY_X) AND (ENEMY_X + 3 >= BULLET_X)
            ldaa    BULLET_X
            ;adda    #0                  ; 弾の右端 (幅1なのでオフセット0)
            suba    ENEMY_S_X,x         ; - 敵の左端
            blt     NEXT_ENEMY_COLLISION ; 弾が敵の完全に左なら衝突しない

            ldaa    ENEMY_S_X,x
            adda    #3                  ; 敵の右端 (幅4なのでオフセット3)
            suba    BULLET_X            ; - 弾の左端
            blt     NEXT_ENEMY_COLLISION ; 敵が弾の完全に左なら衝突しない

            ; --- Y座標の当たり判定 (弾:高さ2, 敵:高さ2) ---
            ; 条件: (BULLET_Y + 1 >= ENEMY_Y) AND (ENEMY_Y + 1 >= BULLET_Y)
            ldaa    BULLET_Y
            adda    #1                  ; 弾の下端 (高さ2なのでオフセット1)
            suba    ENEMY_S_Y,x         ; - 敵の上端
            blt     NEXT_ENEMY_COLLISION ; 弾が敵の完全に上なら衝突しない

            ldaa    ENEMY_S_Y,x
            adda    #1                  ; 敵の下端 (高さ2なのでオフセット1)
            suba    BULLET_Y            ; - 弾の上端
            blt     NEXT_ENEMY_COLLISION ; 敵が弾の完全に上なら衝突しない

            ; 命中！
            clr     BULLET_STATUS ; 弾を非アクティブに
            clr     ENEMY_S_STATUS,x  ; 敵を非アクティブに

            ; --- スコア加算 (敵のスコアを読み込む) ---
            ldaa    ENEMY_S_SCORE,x ; 敵のスコア(BCD)をロード
            adda    SCORE+2         ; スコアの下位2桁に加算
            daa                     ; BCD補正
            staa    SCORE+2
            bcc     SCORE_UPDATED   ; 繰り上がりがなければ更新描画へ

            ; 繰り上がり処理
            ldaa    SCORE+1
            adda    #$01            ; 100の位に1を加算
            daa
            staa    SCORE+1
            bcc     SCORE_UPDATED

            inc     SCORE           ; 10000の位に繰り上がりを反映

SCORE_UPDATED:
            ; --- 爆発音のパラメータを設定し、再生 ---
            ldaa    #110             ; DURATION
            staa    SND_PARAM_DUR
            ldaa    #200            ; PITCH
            staa    SND_PARAM_PITCH
            ldaa    #160            ; PITCH_STEP
            staa    SND_PARAM_STEP
            jsr     PLAY_WAVE

            jsr     DRAW_SCORE      ; スコア表示を更新
            bra     NO_BULLET_COLLISION_LOOP ; 命中したので、このフレームでの他の敵との判定は不要

NEXT_ENEMY_COLLISION:
            ; M6800 equivalent: Add ENEMY_STRUCT_SIZE to X register manually
            ldab    MAIN_TEMP_B
            ldaa    MAIN_TEMP_X+1
            adda    #ENEMY_STRUCT_SIZE
            staa    MAIN_TEMP_X+1
            ldx     MAIN_TEMP_X
            decb
            bne     BULLET_COLLISION_LOOP

NO_BULLET_COLLISION_LOOP:

; --- 3.1.5. 自機と敵弾の当たり判定 ---
            ldx     #ENEMY_ARRAY
            ldab    #MAX_ENEMIES
PLAYER_BULLET_COLLISION_LOOP:
            stab    MAIN_TEMP_B
            stx     MAIN_TEMP_X
            ldaa    ENEMY_S_BULLET_STATUS,x
            beq     NEXT_PLAYER_BULLET_COLLISION ; 弾が非アクティブなら次へ

            ; --- X座標の当たり判定 (自機:幅4, 敵弾:幅1) ---
            ; 条件: (PLAYER_X + 3 >= ENEMY_S_BULLET_X) AND (ENEMY_S_BULLET_X + 0 >= PLAYER_X)
            ldaa    PLAYER_X
            adda    #3                          ; 自機の右端
            suba    ENEMY_S_BULLET_X,x          ; - 敵弾の左端
            blt     NEXT_PLAYER_BULLET_COLLISION ; 自機が弾の完全に左なら衝突しない

            ldaa    ENEMY_S_BULLET_X,x
            ;adda    #0                         ; 敵弾の右端 (幅1なのでオフセット0)
            suba    PLAYER_X                    ; - 自機の左端
            blt     NEXT_PLAYER_BULLET_COLLISION ; 弾が自機の完全に左なら衝突しない

            ; --- Y座標の当たり判定 (自機:高さ3, 敵弾:高さ2) ---
            ; 条件: (PLAYER_Y + 2 >= ENEMY_S_BULLET_Y) AND (ENEMY_S_BULLET_Y + 1 >= PLAYER_Y)
            ldaa    PLAYER_Y
            adda    #2                          ; 自機の下端
            suba    ENEMY_S_BULLET_Y,x          ; - 敵弾の上端
            blt     NEXT_PLAYER_BULLET_COLLISION ; 自機が弾の完全に上なら衝突しない

            ldaa    ENEMY_S_BULLET_Y,x
            adda    #1                          ; 敵弾の下端
            suba    PLAYER_Y                    ; - 自機の上端
            blt     NEXT_PLAYER_BULLET_COLLISION ; 弾が自機の完全に上なら衝突しない

            jsr     GAME_OVER           ; 衝突したらゲームオーバー処理へ
            rts                         ; MAINサブルーチンを抜けてタイトルへ

NEXT_PLAYER_BULLET_COLLISION:
            ldab    MAIN_TEMP_B
;           ldx     MAIN_TEMP_X
            ldaa    MAIN_TEMP_X+1
            adda    #ENEMY_STRUCT_SIZE
            staa    MAIN_TEMP_X+1
            ldx     MAIN_TEMP_X
            decb
            bne     PLAYER_BULLET_COLLISION_LOOP

; --- 3.2. 自機と敵の当たり判定 ---
            ldx     #ENEMY_ARRAY
            ldab    #MAX_ENEMIES
PLAYER_COLLISION_LOOP:
            ldaa    ENEMY_S_STATUS,x
            beq     NEXT_PLAYER_COLLISION ; 敵が非アクティブなら次へ

            ; --- X座標の当たり判定 (自機:幅4, 敵:幅4) ---
            ; 条件: (PLAYER_X + 3 >= ENEMY_X) AND (ENEMY_X + 3 >= PLAYER_X)
            ldaa    PLAYER_X
            adda    #3                      ; 自機の右端 (幅4なのでオフセット3)
            suba    ENEMY_S_X,x             ; - 敵の左端
            blt     NEXT_PLAYER_COLLISION   ; 自機が敵の完全に左なら衝突しない

            ldaa    ENEMY_S_X,x
            adda    #3                      ; 敵の右端 (幅4なのでオフセット3)
            suba    PLAYER_X                ; - 自機の左端
            blt     NEXT_PLAYER_COLLISION   ; 敵が自機の完全に左なら衝突しない

            ; --- Y座標の当たり判定 (自機:高さ3, 敵:高さ2) ---
            ; 条件: (PLAYER_Y + 2 >= ENEMY_Y) AND (ENEMY_Y + 1 >= PLAYER_Y)
            ldaa    PLAYER_Y
            adda    #2                      ; 自機の下端 (高さ3なのでオフセット2)
            suba    ENEMY_S_Y,x             ; - 敵の上端
            blt     NEXT_PLAYER_COLLISION   ; 自機が敵の完全に上なら衝突しない

            ldaa    ENEMY_S_Y,x
            adda    #1                      ; 敵の下端 (高さ2なのでオフセット1)
            suba    PLAYER_Y                ; - 自機の上端
            blt     NEXT_PLAYER_COLLISION   ; 敵が自機の完全に上なら衝突しない

            jsr     GAME_OVER           ; 衝突したらゲームオーバー処理へ
            rts                         ; MAINサブルーチンを抜けてタイトルへ

NEXT_PLAYER_COLLISION:
            stx     MAIN_TEMP_X     
            ldaa    MAIN_TEMP_X+1
            adda    #ENEMY_STRUCT_SIZE
            staa    MAIN_TEMP_X+1
            ldx     MAIN_TEMP_X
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
            ldaa    ENEMY_S_PAT_R,x ; 敵構造体からパターンを読み込む
            staa    PSET_PAT1
            ldaa    ENEMY_S_PAT_L,x ; 敵構造体からパターンを読み込む
            staa    PSET_PAT2
            jsr     PSET4X4     ; 4x4の敵パターンを描画

NEXT_ENEMY_DRAW:
            ldab    MAIN_TEMP_B
            ldx     MAIN_TEMP_X
            ldaa    MAIN_TEMP_X+1
            adda    #ENEMY_STRUCT_SIZE
            staa    MAIN_TEMP_X+1
            ldx     MAIN_TEMP_X
            decb
            bne     DRAW_ENEMY_LOOP

; --- 3.4. 新しい敵弾を描画 ---
            ldx     #ENEMY_ARRAY
            ldab    #MAX_ENEMIES
DRAW_ENEMY_BULLET_LOOP:
            stab    MAIN_TEMP_B
            stx     MAIN_TEMP_X
            ldaa    ENEMY_S_BULLET_STATUS,x
            beq     NEXT_ENEMY_BULLET_DRAW ; 弾が非アクティブならスキップ

            ldaa    #$01        ; 描画モード (Set)
            staa    PSET_MODE
            ldaa    #$03        ; 弾のパターン (%0011)
            staa    PSET_PAT1
            ldaa    ENEMY_S_BULLET_X,x
            staa    PSET_X
            ldaa    ENEMY_S_BULLET_Y,x
            staa    PSET_Y
            jsr     PSET2X2

NEXT_ENEMY_BULLET_DRAW:
            ldab    MAIN_TEMP_B
            ldaa    MAIN_TEMP_X+1
            adda    #ENEMY_STRUCT_SIZE
            staa    MAIN_TEMP_X+1
            ldx     MAIN_TEMP_X
            decb
            bne     DRAW_ENEMY_BULLET_LOOP


; ===============================================================
; --- 4. ウェイト (Wait) ---
; ===============================================================
            ldx     #$800    ; ウェイト時間調整用の値
WAIT_LOOP:
            dex
            bne     WAIT_LOOP

            bra     GMLOP

;***************************************************************
; Game Over Routine
;***************************************************************
GAME_OVER:
; --- 1. プレイヤーの爆発音を再生 ---
            ldaa    #150                ; DURATION
            staa    SND_PARAM_DUR
            ldaa    #220                ; PITCH
            staa    SND_PARAM_PITCH
            ldaa    #100                ; PITCH_STEP
            staa    SND_PARAM_STEP
            jsr     PLAY_WAVE

; --- 2. 爆発エフェクト ---
            ldab    #4                  ; 点滅回数
EXPLOSION_LOOP:
            ; --- 爆発パターンを描画 ---
            stab    MAIN_TEMP_B
            ldaa    PLAYER_X
            staa    PSET_X
            ldaa    PLAYER_Y
            staa    PSET_Y
            ldaa    #$01                ; 描画モード (Set)
            staa    PSET_MODE
            ldaa    #EXPLOSION_PAT_R
            staa    PSET_PAT1
            ldaa    #EXPLOSION_PAT_L
            staa    PSET_PAT2
            jsr     PSET4X4
            jsr     WAIT_SHORT

            ; --- 爆発パターンを消去 ---
            ldaa    PLAYER_X
            staa    PSET_X
            ldaa    PLAYER_Y
            staa    PSET_Y
            ldaa    #$00                ; 消去モード (Clear)
            staa    PSET_MODE
            ldaa    #$FF
            staa    PSET_PAT1
            ldaa    #$FF
            staa    PSET_PAT2
            jsr     PSET4X4
            jsr     WAIT_SHORT

            ldab    MAIN_TEMP_B
            decb
            bne     EXPLOSION_LOOP

; --- 3. "GAME OVER" テキストを描画 ---
            ldx     #$0100 + (32*12) + 11 ; 画面中央あたり
            ldab    #9
            stx     MAIN_TEMP_X
            ldx     #GAMEOVER_TEXT
            jsr     DRAW_TEXT

; --- 4. キー入力を待つ ---
            ; 一定時間待ってからタイトルに戻る
            ldab    #4
WAIT_GO_LOOP:
            jsr     WAIT_SHORT
            decb
            bne     WAIT_GO_LOOP
            rts                 ; 呼び出し元(衝突判定箇所)に戻る

;***************************************************************
; Title Screen Routine
;***************************************************************
TITLE_SCREEN:
; --- 1. Clear VRAM ---
            ldx     #$0100      ; VRAM start address
            clra
TITLE_CLRLOP:
            staa    0,x
            inx
            cpx     #$0400      ; VRAM end address + 1
            bne     TITLE_CLRLOP

; --- 2. Draw Title Text ---
            ldx     #$0100 + (32*10) + 6 ; 画面中央あたり Y=10, X=9
            ldab    #20                 ; "SHOOTING GAME" の文字数
            stx     MAIN_TEMP_X
            ldx     #TITLE_TEXT
            jsr     DRAW_TEXT

; --- 3. Draw Start Message ---
            ldx     #$0100 + (32*15) + 9 ; タイトルの下 Y=15, X=9
            ldab    #13                 ; "PRESS ANY KEY" の文字数
            stx     MAIN_TEMP_X
            ldx     #START_MSG_TEXT
            jsr     DRAW_TEXT

; --- 4. Wait for Key Press ---
WAIT_KEY_PRESS:
            jsr     KEYSCN
            cmpa    #0
            beq     WAIT_KEY_PRESS      ; 何も押されていなければ待機

            rts                         ; 呼び出し元(PROGRAM_LOOP)に戻る

;***************************************************************
; Common Subroutines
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

; --- 何かキーが押されるまで待つサブルーチン ---
WAIT_ANY_KEY:
            jsr     KEYSCN
            cmpa    #0
            beq     WAIT_ANY_KEY      ; 何も押されていなければ待機
            rts

; --- 短時間ウェイト ---
WAIT_SHORT:
            ldx     #$4000
WAIT_S_LOOP:
            dex
            bne     WAIT_S_LOOP
            rts

; --- 残機表示を描画するサブルーチン ---
DRAW_LIVES:
            ; "LIFE:"を描画
            ldx     #$0100      ; VRAMの左上
            ldab    #5          ; "LIFE:"の文字数
            stx     MAIN_TEMP_X
            ldx     #LIFE_TEXT
            jsr     DRAW_TEXT

            ; 残機数を描画
            ldaa    PLAYER_LIVES
            oraa    #$30        ; ASCIIコードに変換
            ldx     #$0100+5    ; "LIFE:"の隣
            staa    0,x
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
;           MAIN_TEMP_X, MAIN_TEMP_A, MAIN_TEMP_B
SPAWN_ENEMY:
            ldx     #ENEMY_ARRAY
            ldab    #MAX_ENEMIES
SPAWN_LOOP:
            ldaa    ENEMY_S_STATUS,x
            beq     FOUND_SLOT      ; ステータスが0 (INACTIVE) なら空きスロット
            stx     MAIN_TEMP_X
            ldaa    MAIN_TEMP_X+1
            adda    #ENEMY_STRUCT_SIZE
            staa    MAIN_TEMP_X+1
            ldx     MAIN_TEMP_X
            decb
            bne     SPAWN_LOOP
            rts                     ; 空きスロットがなければ何もせず終了

FOUND_SLOT:
            ; --- 空きスロット(X)が見つかったので、新しいWAVE_TABLEからデータを読み込む ---
            stx     MAIN_TEMP_X         ; 空きスロットのアドレスを退避
            ldx     WAVE_TABLE_PTR      ; ウェーブテーブルのポインタをロード

            ; --- 1. WAVE_TABLEから敵種別データのアドレス(dw)と初期X(db)を読み込む ---
            ldaa    0,x                 ; 敵種別データアドレス(上位)
            staa    MAIN_TEMP_STR_PTR
            ldaa    1,x                 ; 敵種別データアドレス(下位)
            staa    MAIN_TEMP_STR_PTR+1
            ldaa    2,x                 ; 初期X座標
            staa    MAIN_TEMP_A

            ; --- 2. 敵種別データから各種プロパティを読み込み、敵構造体に設定 ---
            ldx     MAIN_TEMP_STR_PTR   ; Xに敵種別データのアドレスをロード

            ; パスアドレスを設定
            ldaa    ENEMY_TYPE_T_PATH_PTR,x
            ldab    ENEMY_TYPE_T_PATH_PTR+1,x
            ldx     MAIN_TEMP_X         ; 空きスロットのアドレスを復帰
            staa    ENEMY_S_PATH_PTR,x      ; パスアドレス(上位)
            stab    ENEMY_S_PATH_PTR+1,x    ; パスアドレス(下位)

            ; その他のプロパティを設定
            ldx     MAIN_TEMP_STR_PTR   ; 再び敵種別データのアドレスをロード
            ldaa    ENEMY_TYPE_T_PAT_R,x
            ldab    ENEMY_TYPE_T_PAT_L,x
            stx     MAIN_TEMP_STR_PTR   ; Xを退避
            ldx     MAIN_TEMP_X         ; 空きスロットのアドレスを復帰
            staa    ENEMY_S_PAT_R,x
            stab    ENEMY_S_PAT_L,x

            ldx     MAIN_TEMP_STR_PTR   ; 再び敵種別データのアドレスをロード
            ldaa    ENEMY_TYPE_T_SCORE,x
            ldab    ENEMY_TYPE_T_FIRE_INT,x
            ldx     MAIN_TEMP_X         ; 空きスロットのアドレスを復帰
            staa    ENEMY_S_SCORE,x
            stab    ENEMY_S_FIRE_INTERVAL,x
            stab    ENEMY_S_FIRE_TIMER,x    ; 発射タイマーも初期化

            ; --- 3. 座標や状態などの固定値を設定 ---
            ldaa    MAIN_TEMP_A         ; WAVE_TABLEから読み込んだ初期X座標
            staa    ENEMY_S_X,x
            ldaa    #ENEMY_STATE_ACTIVE ; 状態を「アクティブ」に
            staa    ENEMY_S_STATUS,x
            ldaa    #2                  ; 初期Y座標は2 (スコア表示の下)
            staa    ENEMY_S_Y,x
            clr     ENEMY_S_PATH_TIMER,x ; パスタイマーをクリア

            ; --- 4. 次の出現カウンタとWAVE_TABLEポインタを更新 ---
            ldx     WAVE_TABLE_PTR      ; ウェーブテーブルのポインタをロード
            ldaa    3,x                 ; 次の待機時間 (dw+dbの後なのでオフセット3)
            staa    SPAWN_CNTR          ; SPAWN_CNTRに設定
            ldaa    #4                  ; WAVE_TABLEの1エントリは4バイト(dw+db+db)
            adda    WAVE_TABLE_PTR+1
            staa    WAVE_TABLE_PTR+1
            ldaa    #0
            adca    WAVE_TABLE_PTR
            staa    WAVE_TABLE_PTR

            ; --- 6. ポインタが終端に達したら先頭に戻す ---
            ldx     WAVE_TABLE_PTR
            cpx     #WAVE_TABLE_END
            bne     SPAWN_DONE          ; ポインタが終端でなければ完了
            ldx     #WAVE_TABLE         ; 終端に達したので先頭に戻す
            stx     WAVE_TABLE_PTR

SPAWN_DONE:
            rts

;***************************************************************
; Enemy AI Subroutines
;***************************************************************
; --- データ駆動型 汎用敵AIサブルーチン ---
; 敵の移動パステーブルを解釈・実行する
; Entry: X = 敵構造体へのポインタ
; Clobbers: A, B, X (ただしサブルーチン内で退避・復帰される)
UPDATE_ENEMY_AI:
            stx     MAIN_TEMP_X         ; 敵ポインタ(X)を退避

            ; --- 状態によって処理を分岐 ---
            ldaa    ENEMY_S_STATUS,x
            cmpa    #ENEMY_STATE_TRACKING
            bne     AI_PATH_MODE_CONTINUE ; 追尾モードでなければパスモードへ
            jmp     AI_TRACKING_MODE    ; 追尾モードならジャンプ
AI_PATH_MODE_CONTINUE:

AI_PATH_MODE:
            ; --- パス実行モード ---
            ldaa    ENEMY_S_PATH_TIMER,x
            bne     AI_PATH_TIMER_DEC   ; タイマーが0でなければデクリメントへ
            jmp     AI_READ_NEXT_PATH   ; タイマーが0なら次のパスデータを読む

AI_PATH_TIMER_DEC:
            dec     ENEMY_S_PATH_TIMER,x ; タイマーをデクリメント
            jmp     AI_EXIT              ; 今回のフレームは移動のみで終了

AI_READ_NEXT_PATH:
            ; 敵構造体から現在のパスポインタを読み出し、Xにセット
            ldaa    ENEMY_S_PATH_PTR,x
            staa    MAIN_TEMP_STR_PTR
            ldaa    ENEMY_S_PATH_PTR+1,x
            staa    MAIN_TEMP_STR_PTR+1
            ldx     MAIN_TEMP_STR_PTR   ; Xにパスポインタをロード

            ; パスデータを1バイト読み込み、コマンドを判定
            ldaa    0,x                     ; パスデータを1バイト読み込み
            cmpa    #PATH_END
            beq     AI_CMD_END
            cmpa    #PATH_TRACK_PLAYER
            beq     AI_CMD_TRACK
            cmpa    #PATH_LOOP
            beq     AI_CMD_LOOP

            ; コマンドでなければ移動ベクトルとして処理 (Xはパスデータを指したまま)
            bra     AI_PROCESS_VECTOR

AI_CMD_END:
            ldx     MAIN_TEMP_X         ; 敵ポインタを復帰
            clr     ENEMY_S_STATUS,x    ; 敵を非アクティブに
            jmp     AI_EXIT

AI_CMD_LOOP:
            inx                         ; パスポインタをジャンプ先アドレス(上位)へ
            ldab    0,x                 ; ジャンプ先アドレス(上位)
            inx                         ; パスポインタをジャンプ先アドレス(下位)へ (Xは2バイト進む)
            ldaa    0,x
            ldx     MAIN_TEMP_X         ; 敵ポインタを復帰
            stab    ENEMY_S_PATH_PTR,x
            staa    ENEMY_S_PATH_PTR+1,x
            bra     AI_READ_NEXT_PATH   ; ループ先から再度パスを読み込む

AI_CMD_TRACK:
            ; --- パスから加速度パラメータを読み込む ---
            ; AI_READ_NEXT_PATHから来た時点で、XはPATH_TRACK_PLAYERコマンドを指している
            inx                         ; パスポインタを加速度パラメータへ
            ldaa    0,x                 ; 加速度をロード
            stx     MAIN_TEMP_STR_PTR   ; パスポインタを退避
            ldx     MAIN_TEMP_X         ; 敵ポインタを復帰
            staa    ENEMY_S_ACCEL,x     ; 加速度をACCELに保存

            ; --- 敵構造体内のパスポインタを更新 ---
            ldx     MAIN_TEMP_STR_PTR   ; 更新されたパスポインタを復帰
            inx                         ; パスポインタをパラメータの次へ
            stx     MAIN_TEMP_STR_PTR   ; 新しいパスポインタを退避
            ldx     MAIN_TEMP_X         ; 敵ポインタを復帰
            ldaa    MAIN_TEMP_STR_PTR
            staa    ENEMY_S_PATH_PTR,x
            ldaa    MAIN_TEMP_STR_PTR+1
            staa    ENEMY_S_PATH_PTR+1,x

            ldaa    #ENEMY_STATE_TRACKING ; 状態を「追尾モード」に
            ldx     MAIN_TEMP_X         ; 敵ポインタを復帰
            staa    ENEMY_S_STATUS,x
            clr     ENEMY_S_VEL_X,x     ; X方向の速度は0から開始
            ldaa    #1                  ; Y方向の速度を+1(降下)に設定
            staa    ENEMY_S_VEL_Y,x
            ; TODO: パスから追尾速度パラメータを読み込む処理
            jmp     AI_EXIT

AI_PROCESS_VECTOR:
            ; Xはパスデータ(dX)を指している状態
            ; 1. dX, dY, timerを適用
            ldaa    0,x                 ; dX
            stx     MAIN_TEMP_STR_PTR   ; パスポインタ(X)を退避
            ldx     MAIN_TEMP_X         ; 敵ポインタを復帰
            adda    ENEMY_S_X,x
            staa    ENEMY_S_X,x         ; X座標を更新

            ldx     MAIN_TEMP_STR_PTR   ; パスポインタを復帰
            inx                         ; dYを指す
            ldaa    0,x                 ; dY
            ldx     MAIN_TEMP_X         ; 敵ポインタを復帰
            adda    ENEMY_S_Y,x
            staa    ENEMY_S_Y,x         ; Y座標を更新

            ldx     MAIN_TEMP_STR_PTR   ; パスポインタを復帰
            inx
            inx                         ; 持続フレーム数を指す
            ldaa    0,x                 ; 持続フレーム数
            deca                        ; 1引いてタイマーにセット
            ldx     MAIN_TEMP_X         ; 敵ポインタを復帰
            staa    ENEMY_S_PATH_TIMER,x

            ; 2. 敵構造体内のパスポインタを3バイト進める
            ldx     MAIN_TEMP_STR_PTR   ; パスポインタを復帰
            inx
            inx
            inx
            stx     MAIN_TEMP_STR_PTR   ; 新しいパスポインタを退避
            ldx     MAIN_TEMP_X         ; 敵ポインタを復帰
            ldaa    MAIN_TEMP_STR_PTR
            staa    ENEMY_S_PATH_PTR,x
            ldaa    MAIN_TEMP_STR_PTR+1
            staa    ENEMY_S_PATH_PTR+1,x
            bra     AI_EXIT

AI_TRACKING_MODE:
            ; --- 追尾モード (純粋な加速度モデル) ---
            ; プレイヤーの方向に向かって、パスで指定された加速度で速度を変化させる。
            ldx     MAIN_TEMP_X         ; 敵ポインタ(X)を復帰

            ; --- 1. X方向の速度を調整 ---
            ldaa    PLAYER_X
            suba    ENEMY_S_X,x
            beq     ADJUST_VEL_Y        ; X座標が同じなら何もしない
            bpl     ACCEL_X_RIGHT       ; プレイヤーが右なら右へ加速
            ; プレイヤーが左なら左へ加速 (速度から加速度を引く)
            ldab    ENEMY_S_VEL_X,x
            subb    ENEMY_S_ACCEL,x
            stab    ENEMY_S_VEL_X,x
            bra     ADJUST_VEL_Y
ACCEL_X_RIGHT:
            ; プレイヤーが右なら右へ加速 (速度に加速度を足す)
            ldab    ENEMY_S_VEL_X,x
            addb    ENEMY_S_ACCEL,x
            stab    ENEMY_S_VEL_X,x
ADJUST_VEL_Y:
            ; --- 3. 調整後の速度で位置を更新 ---
            ; Y方向の速度はAI_CMD_TRACKで設定された一定値のまま
            ldaa    ENEMY_S_VEL_X,x
            adda    ENEMY_S_X,x
            staa    ENEMY_S_X,x
            ldaa    ENEMY_S_VEL_Y,x
            adda    ENEMY_S_Y,x
            staa    ENEMY_S_Y,x

AI_EXIT:
            ; --- 画面外(下)に出た敵を消去する ---
            ;ldx     MAIN_TEMP_X         ; 敵ポインタを復帰
            ldaa    ENEMY_S_Y,x         ; Y座標をロード
            cmpa    #47                 ; 画面下端(47)と比較
            blt     AI_EXIT_DONE        ; 画面内なら何もしない
            clr     ENEMY_S_STATUS,x    ; 画面外ならステータスをクリア

AI_EXIT_DONE:
            ; --- 弾の発射処理 (AIモードに関わらず最後に実行) ---
            ldx     MAIN_TEMP_X         ; 敵ポインタを復帰
            ldaa    ENEMY_S_FIRE_INTERVAL,x ; 発射間隔(0なら発射しない)
            beq     AI_FIRE_EXIT        ; 0なら発射処理をスキップ

            ldaa    ENEMY_S_BULLET_STATUS,x ; 既に弾を撃っているか？
            bne     AI_FIRE_EXIT        ; 撃っているなら今回は発射しない

            dec     ENEMY_S_FIRE_TIMER,x ; 発射タイマーをデクリメント
            bne     AI_FIRE_EXIT        ; 0でなければ今回は発射しない

            ; --- 発射タイミング！ ---
            ldaa    ENEMY_S_FIRE_INTERVAL,x ; 発射間隔を読み込み
            staa    ENEMY_S_FIRE_TIMER,x ; タイマーをリセット

            ldaa    #1                  ; 弾の状態をアクティブに
            staa    ENEMY_S_BULLET_STATUS,x

            ldaa    ENEMY_S_X,x         ; 弾の初期位置を設定
            adda    #1                  ; (敵の中央から)
            staa    ENEMY_S_BULLET_X,x
            ldaa    ENEMY_S_Y,x
            adda    #2                  ; (敵の下から)
            staa    ENEMY_S_BULLET_Y,x

            ; --- 敵弾の発射音 ---
            ldaa    #40                 ; DURATION
            staa    SND_PARAM_DUR
            ldaa    #150                ; PITCH
            staa    SND_PARAM_PITCH
            jsr     PLAY_WAVE           ; PLAY_WAVEはSND_PARAM_STEPを破壊しない
AI_FIRE_EXIT:
            rts

;***************************************************************
; Data Tables
;***************************************************************
            org     $3700

; --- 4x4ドットパターンデータの構造解説 ---
; PSET4X4サブルーチンで使用される4x4ドットのパターンは、2バイトで定義される。
;   1バイト目: 右半分 (2x4ピクセル) のパターン
;   2バイト目: 左半分 (2x4ピクセル) のパターン
;
; 各バイトは `%xxxxyyyy` の形式で、上下2つの2x2ブロックに分かれる。
;   `xxxx`: 上半分 (2x2ピクセル) のパターン
;   `yyyy`: 下半分 (2x2ピクセル) のパターン
;
; 各4ビット (`xxxx` または `yyyy`) は、2x2ピクセルの各ドットに対応する。
; ビットの並び順は `3210` で、ピクセル位置は以下の通り。
;
;   ビット位置:   1 3
;                 0 2
;
;   (例: ビット3が右上、ビット2が右下、ビット1が左上、ビット0が左下)

; --- 新しい敵種別定義データ ---
; 各敵の特性を定義する。アセンブラがアドレスを解決する。
; フォーマット: dw 移動パスアドレス, db パターン右, db パターン左, db スコア(BCD), db 発射間隔
ENEMY_TYPE_SCOUT:
    dw   PATH_SCOUT      ; 移動パスのアドレス
    db   %10010000       ; 描画パターン右 (V shape)
    db   %01100000       ; 描画パターン左 (V shape)
    db   $10             ; スコア (BCDで10点)
    db   15              ; 発射間隔

ENEMY_TYPE_FIGHTER:
    dw   PATH_FIGHTER    ; 移動パスのアドレス
    db   %01110010       ; 描画パターン右 (戦闘機らしい形状)
    db   %11011000       ; 描画パターン左 (戦闘機らしい形状)
    db   $30             ; スコア (BCDで30点)
    db   30              ; 発射間隔

ENEMY_TYPE_ACROBAT:
    dw   PATH_ACROBAT
    db   %10010110       ; 描画パターン右 (X shape)
    db   %01101001       ; 描画パターン左 (X shape)
    db   $80             ; スコア (BCDで80点)
    db   0               ; 発射しない

; --- 移動パステーブル ---
; 各エントリは (dX, dY, 持続フレーム数) の3バイトで構成

; サインカーブで降下し続けるパス
PATH_SCOUT:
            db   +2, +1, 1      ; SINE_TABLEの差分から計算したdX, dYは常に+1
            db   +3, +1, 1
            db   +2, +1, 1
            db   +1, +1, 1
            db   +2, +1, 1
            db   +1, +1, 1
            db   +1, +1, 1
            db   +0, +1, 1
            db   +0, +1, 1
            db   -1, +1, 1
            db   -1, +1, 1
            db   -2, +1, 1
            db   -1, +1, 1
            db   -2, +1, 1
            db   -3, +1, 1
            db   -2, +1, 1
            db   -2, +1, 1
            db   -3, +1, 1
            db   -2, +1, 1
            db   -1, +1, 1
            db   -2, +1, 1
            db   -1, +1, 1
            db   -1, +1, 1
            db   +0, +1, 1
            db   +0, +1, 1
            db   +1, +1, 1
            db   +1, +1, 1
            db   +2, +1, 1
            db   +1, +1, 1
            db   +2, +1, 1
            db   +3, +1, 1
            db   +2, +1, 1
            db   PATH_LOOP, hi PATH_SCOUT, lo PATH_SCOUT ; パスの先頭に戻る

; 画面中央まで直進し、滑らかにプレイヤーを追尾し始めるパス
PATH_FIGHTER:
            db   0, +1, 20  ; 20フレーム、真下に降下
            db   PATH_TRACK_PLAYER, 1 ; 加速度1でプレイヤー追尾を開始
            db   PATH_END

; ジグザグに降下し、その後上昇して離脱するパス
PATH_ACROBAT:
            ; --- 降下フェーズ (PATH_SCOUTの前半16ステップ) ---
            db   +2, +1, 1
            db   +3, +1, 1
            db   +2, +1, 1
            db   +1, +1, 1
            db   +2, +1, 1
            db   +1, +1, 1
            db   +1, +1, 1
            db   +0, +1, 1
            db   +0, +1, 1
            db   -1, +1, 1
            db   -1, +1, 1
            db   -2, +1, 1
            db   -1, +1, 1
            db   -2, +1, 1
            db   -3, +1, 1
            db   -2, +1, 1
            ; --- ダイナミックな宙返りフェーズ (12ステップで円を描く) ---
            db   -3,  0, 1 ; 左
            db   -2, -1, 1 ; 左上
            db   -1, -2, 1 ; 左上 (急)
            db    0, -3, 1 ; 上
            db   +1, -2, 1 ; 右上 (急)
            db   +2, -1, 1 ; 右上
            db   +3,  0, 1 ; 右
            db   +2, +1, 1 ; 右下
            db   +1, +2, 1 ; 右下 (急)
            db    0, +3, 1 ; 下
            db   -1, +2, 1 ; 左下 (急)
            db   -2, +1, 1 ; 左下 (ループ完了)

            ; --- 上昇フェーズ (PATH_SCOUTの後半16ステップのYを反転) ---
            db   -2, -1, 1
            db   -3, -1, 1
            db   -2, -1, 1
            db   -1, -1, 1
            db   -2, -1, 1
            db   -1, -1, 1
            db   -1, -1, 1
            db   +0, -1, 1
            db   +0, -1, 1
            db   +1, -1, 1
            db   +1, -1, 1
            db   +2, -1, 1
            db   PATH_END

; --- Explosion Character Pattern ---
EXPLOSION_PAT_R equ     %01101001
EXPLOSION_PAT_L equ     %10010110

SCORE_TEXT:
            fcc "SCORE:"

LIFE_TEXT:
            fcc "LIFE:"

TITLE_TEXT:
            fcc "GEMINI SHOOTING GAME"

GAMEOVER_TEXT:
            fcc "GAME OVER"

START_MSG_TEXT:
            fcc "PRESS ANY KEY"


; --- Wave Table Definition ---
; フォーマット: dw 敵データアドレス, db 初期X, db 次までの待機時間
WAVE_TABLE:
            ; --- Wave 1: SCOUTのV字攻撃 ---
            ; 左右からSCOUTが連続で出現し、V字の編隊を組む
            dw  ENEMY_TYPE_SCOUT
            db  10, 20
            dw  ENEMY_TYPE_SCOUT
            db  50, 20
            dw  ENEMY_TYPE_SCOUT
            db  15, 20
            dw  ENEMY_TYPE_SCOUT
            db  45, 40

            ; --- Wave 2: FIGHTERと護衛機 ---
            ; 中央にFIGHTERが出現し、直後に両サイドから護衛のSCOUTが出現
            dw  ENEMY_TYPE_FIGHTER
            db  30, 50
            dw  ENEMY_TYPE_SCOUT
            db  10, 10
            dw  ENEMY_TYPE_SCOUT
            db  50, 50

            ; --- Wave 3: ACROBATのダンス ---
            ; 左右から時間差でACROBATが出現し、プレイヤーを翻弄する
            dw  ENEMY_TYPE_ACROBAT
            db  10, 60
            dw  ENEMY_TYPE_ACROBAT
            db  50, 60

WAVE_TABLE_END: ; テーブルの終端を示すラベル

            end
