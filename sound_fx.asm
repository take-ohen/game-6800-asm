; =================================================
; 汎用サウンドエフェクト再生エンジン
; =================================================
;
; 使い方:
;   1. main.asmで定義された固定メモリ位置にパラメータを設定する。
;      - SND_PARAM_DUR: 音の長さ
;      - SND_PARAM_PITCH: 開始時の音の高さ
;      - SND_PARAM_STEP: ピッチの変化量
;   2. jsr PLAY_WAVE を呼び出す。
;
;-------------------------------------------------
; 定数定義
;-------------------------------------------------
DAC_PORT        equ     $EE80
PITCH_UPDATE_FREQ equ   4       ; 何サンプル毎にピッチを更新するか
WAVE_LEN        equ     16      ; 波形テーブルの長さ

;-------------------------------------------------
; サブルーチンが使用するRAM上の内部変数
;-------------------------------------------------
SND_SAMPLE_COUNTER  rmb     1       ; 残りサンプル数カウンタ
SND_DELAY_VAR       rmb     1       ; 現在のディレイ値 (1バイト)
SND_PITCH_UPDATE_CNT rmb    1       ; ピッチ更新間引き用カウンタ
SND_WAVE_POINTER    rmb     2       ; 波形テーブルの再生ポインタ
SND_VOL_TH_1        rmb     1       ; 音量を50%に切り替える閾値
SND_VOL_TH_2        rmb     1       ; 音量を25%に切り替える閾値

;****************************************************************
;* サウンドエフェクト再生サブルーチン
;****************************************************************
PLAY_WAVE:
            ; --- パラメータの初期設定 ---
            ldab    SND_PARAM_DUR   ; 固定メモリからパラメータを読み込み
            stab    SND_SAMPLE_COUNTER ; 内部カウンタに設定
            ldaa    SND_PARAM_PITCH   ; 固定メモリからパラメータを読み込み
            staa    SND_DELAY_VAR     ; 内部カウンタに設定
            ldaa    #PITCH_UPDATE_FREQ
            staa    SND_PITCH_UPDATE_CNT
            ldx     #SND_WAVE_100   ; 波形テーブルの先頭アドレスをセット
            stx     SND_WAVE_POINTER

            ; --- 音量切り替え閾値の高速計算 ---
            ldaa    SND_PARAM_DUR   ; DURATIONの値をロード
            lsra                    ; 2で割り、50%の閾値を求める
            staa    SND_VOL_TH_1
            lsra                    ; さらに2で割り、25%の閾値を求める
            staa    SND_VOL_TH_2


PLAY_LOOP:
            ;----------------------------------------
            ; 1. サンプル読み込み & DAC出力
            ;----------------------------------------
            ldaa    0,x             ; サンプル値を取得 (常にWAVE_100から)

            ; --- 音量制御 (読み込んだデータをシフト) ---
            ldab    SND_SAMPLE_COUNTER
            cmpb    SND_VOL_TH_1    ; 50%の閾値より大きいか？
            bhi     VOL_SET_DONE    ; YES -> 100% (何もしない)
            ; (50%以下が確定)
            lsra                    ; 音量を50%に下げる (1回右シフト)
            cmpb    SND_VOL_TH_2    ; 25%の閾値より大きいか？
            bhi     VOL_SET_DONE    ; YES -> 50% (処理完了)
            ; (25%以下が確定)
            lsra                    ; さらに音量を25%に下げる (もう1回右シフト)
VOL_SET_DONE:
            staa    DAC_PORT            ; 最終的なサンプル値をDACへ出力
            jsr     DELAY               ; 現在のディレイ値でウェイト

            ;----------------------------------------
            ; 2. ピッチ更新 (間引き処理)
            ;----------------------------------------
            dec     SND_PITCH_UPDATE_CNT
            bne     UPDATE_COUNTER
            ldaa    #PITCH_UPDATE_FREQ  ; カウンタをリセット
            staa    SND_PITCH_UPDATE_CNT
            ; --- 実際のピッチ更新処理 ---
            ldaa    SND_DELAY_VAR
            adda    SND_PARAM_STEP
            staa    SND_DELAY_VAR

UPDATE_COUNTER:
            ;----------------------------------------
            ; 3. ループ制御 & 再生ポインタの更新
            ;----------------------------------------
            dec     SND_SAMPLE_COUNTER  ; 残りサンプルカウンタを減らす
            beq     PLAY_EXIT           ; 0なら再生終了
            inx                         ; ポインタを次に進める
            cpx     #(SND_WAVE_100 + WAVE_LEN) ; 終端アドレスと比較
            bne     STORE_POINTER       ; 終端でなければそのまま保存
            ldx     #SND_WAVE_100       ; 終端ならポインタを先頭に戻す
STORE_POINTER:
            stx     SND_WAVE_POINTER    ; 更新したポインタをメモリに書き戻す
            bra     PLAY_LOOP           ; Xレジスタの値を保持したままループ先頭へ

PLAY_EXIT:
            clr     DAC_PORT        ; 再生終了後、DACをオフにする
            rts

;****************************************************************
;* 固定時間ウェイト (8bitカウンタ使用)
;****************************************************************
DELAY:
            ldab    SND_DELAY_VAR   ; ディレイ値をカウンタとしてロード (8bit)
            beq     DELAY_EXIT      ; ディレイ値が0なら即終了
DELAY_LOOP:
            decb                    ; 8bitカウンタをデクリメント
            bne     DELAY_LOOP      ; 0でなければループ
DELAY_EXIT:
            rts

;****************************************************************
;* 爆発音 波形テーブル
;****************************************************************
SND_WAVE_100: ; 音量100%
            db  $3A, $1E, $24, $0C, $34, $1F, $28, $10
            db  $14, $38, $02, $2E, $18, $3C, $0A, $2A
