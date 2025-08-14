* constant
BRDR_XL         EQU       2
BRDR_XR         EQU       58
MYCHAR1         EQU       $49
MYCHAR2         EQU       $DD
ERASE_CH        EQU       $00
V_KEY            EQU     'V
M_KEY            EQU     'M         
* Valuables
                ORG     $2A00
MYCHAR_X       FCB     32
MYCHAR_Y       FCB     36
MYNEW_X         RMB     1
* MAIN
                ORG     $2000
KYBD            JSR     $F00F
                BCS     KYBD
                CMPA    #V_KEY
                BEQ     MOVE_LEFT
                CMPA    #M_KEY
                BEQ     MOVE_RIGHT
                BRA     KYBD
MOVE_LEFT       LDAA    MYCHAR_X
                CMPA    #BRDR_XL
                BEQ     KYBD
                DECA
                STAA    MYNEW_X
                JSR     ERASE_MY
                BRA     DRAW_MY
MOVE_RIGHT      LDAA    MYCHAR_X
                CMPA    #BRDR_XR
                BEQ     KYBD
                INCA
                STAA    MYNEW_X
                JSR     ERASE_MY                
DRAW_MY         LDAA    MYNEW_X
                STAA    MYCHAR_X
                STAA    PLOT_X
                LDAA    MYCHAR_Y
                STAA    PLOT_Y
                LDAA    #MYCHAR1
                STAA    CHAR0
                LDAA    #MYCHAR2
                STAA    CHAR1
                JSR     DRAW4
                BRA     KYBD
*---------
*ERASE MY 4*4
*
*---------
ERASE_MY        LDAA    MYCHAR_X
                STAA    PLOT_X
                LDAA    MYCHAR_Y
                STAA    PLOT_Y
                LDAA    #ERASE_CH
                STAA    CHAR0
                LDAA    #ERASE_CH
                STAA    CHAR1
                JSR     DRAW4
                RTS
* DRAW 4x4 CHAR
                ORG     $3A00
PLOT_X          RMB     1
PLOT_Y          RMB     1
CHAR0           RMB     1       ;C0 char
CHAR1           RMB     1       ;C1 char
* Tables
X0              FCB 0,4,8,12,0,4,8,12,0,4,8,12,0,4,8,12
X1              FCB 0,6,3,0,9,3,0,9,6,0,9,6,3,9,6,3
Y0              FCB 0,15,3,0,12,3,3,12,12,3,15,12,0,15,15,0
Y1              FCB 0,6,8,6,8,14,0,14,0,6,8,6,8,14,0,14
Z0              FCB 0,12,12,0,0,12,12,0,0,12,12,0,0,12,12,0
Z1              FCB 0,3,0,0,3,0,0,3,3,0,3,3,0,3,3,0
Z2              FCB 0,8,0,8,0,8,0,8,0,8,0,8,0,8,0,8
Z3              FCB 0,0,6,0,6,6,0,6,0,0,6,0,6,6,0,6
* Valuables
PLOT_CDTN       RMB     1       ;プロット場所、偶数奇数およびアドレス計算
CHAR0_MSB       RMB     1       ; D0
CHAR0_LSB       RMB     1       ; D1
CHAR1_MSB       RMB     1       ; E0
CHAR1_LSB       RMB     1       ; E1
* Valuables with frequently 
                ORG     $43
PLOT_ADDR       RMB     2       ;A0=$100+X9+Y9*32
TEMP_IX         RMB     2
TEMP_8          RMB     1
* BASIC 50 Line
* X9=INT(X/2):Y9=INT(Y/2) 
* PLOT_CDTN   1bit 0bit = X Y    0 --> even, 1 --> odd
                ORG     $3B00
DRAW4           CLRA            
                LSR     PLOT_X       ;0->M->C
                ROLA                 ;C<-A<-C
                LSR     PLOT_Y       ;0->M->C
                ROLA                ;C<-A<-C
                STAA    PLOT_CDTN   
* A0=$100+X9+Y9*32
                LDAA    PLOT_Y
                CLRB
                ASLA
                ROLB
                ASLA
                ROLB
                ASLA
                ROLB
                ASLA
                ROLB
                ASLA
                ROLB
                ADDA    PLOT_X
                ADCB    #1
                STAB    PLOT_ADDR
                STAA    PLOT_ADDR+1
* BASIC 60 Line
* C0, C1
*             PLOT X
*            + --- + --- +
*  PLOT_Y CO | D0  | D1  |         
*            + --- + --- +        
*         C1 | E0  | E1  |
*            + --- + --- +
*
                LDAA    CHAR0
                ANDA    #$F
                STAA    CHAR0_LSB
                LDAA    CHAR0
                LSRA
                LSRA
                LSRA
                LSRA
                STAA    CHAR0_MSB
                LDAA    CHAR1
                ANDA    #$F
                STAA    CHAR1_LSB
                LDAA    CHAR1
                LSRA
                LSRA
                LSRA
                LSRA
                STAA    CHAR1_MSB
* BASIC 70-100 Line                               
* Branch PLOT 
                LDAA    PLOT_CDTN
                CMPA    #1
                BEQ     XE_YO_J     ;Z=1 X even, Y odd
                LSRA
                BEQ     XE_YE       ;Z=1 X even, Y even 
                BCC     XO_YE       ;C=0 X odd, Y even
                BRA     XO_YO_J       ;else X odd, Y odd
* JUMP TABLE FOR XE_YO and X0_YO
XE_YO_J         JMP     XE_YO
XO_YO_J         JMP     XO_YO
* PLOTTING
* X even, Y even  (Basic Line 210)
XE_YE:          LDX     PLOT_ADDR
                LDAA    CHAR0_MSB
                STAA    0,X
                LDAA    CHAR0_LSB
                STAA    1,X
                LDAA    CHAR1_MSB
                STAA    32,X
                LDAA    CHAR1_LSB
                STAA    33,X
                RTS
* X odd, Y even, 1, 0 (Basic Line 310)  ----------- 
* P=X1(D0+1)+X0(D1+1)
XO_YE:
*               Areg = X1(D0)          
                LDX     #X1
                LDAA    CHAR0_MSB
                JSR     GET_TBL_VAL
                LDAA    0,X
                STAA    TEMP_8
*               Breg = X0(D1)          
                LDX     #X0
                LDAA    CHAR0_LSB
                JSR     GET_TBL_VAL
                LDAA    0,X
*               A <- X1(D0) + X0(D1)
                ADDA    TEMP_8
* P=P-INT(P/16)*16 = Areg
                ANDA    #$F
* Basic Line 320
* POKE A0,X0(D0+1),P,X1(D1+1)
                LDX     PLOT_ADDR
                STAA    1,X
* X0(D0+1)
                LDX     #X0
                LDAA    CHAR0_MSB
                JSR     GET_TBL_VAL
                LDAA    0,X
                LDX     PLOT_ADDR
                STAA    0,X
* X1(D1+1)
                LDX     #X1
                LDAA    CHAR0_LSB
                JSR     GET_TBL_VAL
                LDAA    0,X
                LDX     PLOT_ADDR
                STAA    2,X
* Basic Line 330 
* P=X1(E0+1)+X0(E1+1)
*               Areg = X1(E0+1)
                LDX     #X1
                LDAA    CHAR1_MSB
                JSR     GET_TBL_VAL
                LDAA    0,X
                STAA    TEMP_8
*               Breg = X0(E1+1)          
                LDX     #X0
                LDAA    CHAR1_LSB
                JSR     GET_TBL_VAL
                LDAA    0,X
*               A <- X1(E0) + X0(E1)
                ADDA    TEMP_8
* P=P-INT(P/16)*16 = Areg
                ANDA    #$F
* BASIC Line 340
* POKE A0+$20,X0(E0+1),P,X1(E1+1)
                LDX     PLOT_ADDR
                STAA    $21,X
* X0(E0+1)
                LDX     #X0
                LDAA    CHAR1_MSB
                JSR     GET_TBL_VAL
                LDAA    0,X
                LDX     PLOT_ADDR
                STAA    $20,X
* X1(E1+1)
                LDX     #X1
                LDAA    CHAR1_LSB
                JSR     GET_TBL_VAL
                LDAA    0,X
                LDX     PLOT_ADDR
                STAA    $22,X
                RTS
* X even, Y odd (Basic Line 400 )
* P=Y1(D0+1)+Y0(E0+1)
XE_YO:         
*               Areg = Y1(D0)          
                LDX     #Y1
                LDAA    CHAR0_MSB 
                JSR     GET_TBL_VAL
                LDAA    0,X
                STAA    TEMP_8
*               Breg = Y0(E0)          
                LDX     #Y0
                LDAA    CHAR1_MSB
                JSR     GET_TBL_VAL
                LDAA    0,X
*               A <- X1(D0) + X0(D1)
                ADDA    TEMP_8
* P=P-INT(P/16)*16 = Areg
                ANDA    #$F
* Basic Line 420
* POKE A0+$20,P
                LDX     PLOT_ADDR
                STAA    $20,X
* POKE A0,Y0(D0+1)
                LDX     #Y0
                LDAA    CHAR0_MSB 
                JSR     GET_TBL_VAL
                LDAA    0,X
                LDX     PLOT_ADDR
                STAA    0,X
* POKE A0+$40,Y1(E0+1)                
                LDX     #Y1
                LDAA    CHAR1_MSB 
                JSR     GET_TBL_VAL
                LDAA    0,X
                LDX     PLOT_ADDR
                STAA    $40,X
* BASIC Line 430
* P=Y1(D1+1)+Y0(E1+1)
*               Areg = Y1(D1)          
                LDX     #Y1
                LDAA    CHAR0_LSB 
                JSR     GET_TBL_VAL
                LDAA    0,X
                STAA    TEMP_8
*               Breg = Y0(E1)          
                LDX     #Y0
                LDAA    CHAR1_LSB
                JSR     GET_TBL_VAL
                LDAA    0,X
*               A <- X1(D0) + X0(D1)    
                ADDA    TEMP_8
* P=P-INT(P/16)*16 = Areg
                ANDA    #$F
* BASIC Line 440
* POKE A0+$21,P
                LDX     PLOT_ADDR
                STAA    $21,X
* POKE A0+1,Y0(D1+1)
                LDX     #Y0
                LDAA    CHAR0_LSB 
                JSR     GET_TBL_VAL
                LDAA    0,X
                LDX     PLOT_ADDR
                STAA    1,X
* POKE A0+$41,Y1(E1+1)
                LDX     #Y1
                LDAA    CHAR1_LSB 
                JSR     GET_TBL_VAL
                LDAA    0,X
                LDX     PLOT_ADDR
                STAA    $41,X
                RTS
* X odd, Y odd (Basic Line 500) -----------
* P=Z1(D0+1)+Z0(D1+1)
XO_YO:
*               Areg = Z1(D0)          
                LDX     #Z1
                LDAA    CHAR0_MSB 
                JSR     GET_TBL_VAL
                LDAA    0,X
                STAA    TEMP_8
*               Breg = Z0(D1)          
                LDX     #Z0
                LDAA    CHAR0_LSB
                JSR     GET_TBL_VAL
                LDAA    0,X
*               A <- Z1(D0) + Z0(D1)    
                ADDA    TEMP_8
* P=P-INT(P/16)*16 = Areg
                ANDA    #$F
* BASIC Line 520
* POKE POKE A0+1,P
                LDX     PLOT_ADDR
                STAA    1,X
* POKE A0,Z0(D0+1)
                LDX     #Z0
                LDAA    CHAR0_MSB 
                JSR     GET_TBL_VAL
                LDAA    0,X
                LDX     PLOT_ADDR
                STAA    0,X
* POKE A0+2,Z1(D1+1)
                LDX     #Z1
                LDAA    CHAR0_LSB 
                JSR     GET_TBL_VAL
                LDAA    0,X
                LDX     PLOT_ADDR
                STAA    2,X
* BASIC Line 530
* P=Z2(D0+1)+Z0(E0+1)
*               Areg = Z2(D0)          
                LDX     #Z2
                LDAA    CHAR0_MSB 
                JSR     GET_TBL_VAL
                LDAA    0,X
                STAA    TEMP_8
*               Breg = Z0(E0)          
                LDX     #Z0
                LDAA    CHAR1_MSB
                JSR     GET_TBL_VAL
                LDAA    0,X
*               A <- Z1(D0) + Z0(D1)    
                ADDA    TEMP_8
* P=P-INT(P/16)*16 = Areg
                ANDA    #$F
* BASIC Line 540
* POKE A0+$20,P
                LDX     PLOT_ADDR
                STAA    $20,X
* BASIC Line 550
* P=Z3(D0+1)+Z2(D1+1)+Z1(E0+1)+Z0(E1+1)
*               Areg = Z3(D0)          
                LDX     #Z3
                LDAA    CHAR0_MSB 
                JSR     GET_TBL_VAL
                LDAA    0,X
                STAA    TEMP_8
*               Breg = Z2(D1)          
                LDX     #Z2
                LDAA    CHAR0_LSB
                JSR     GET_TBL_VAL
                LDAA    0,X
*               A <- Z1(D0) + Z0(D1)    
                ADDA    TEMP_8
                STAA    TEMP_8
*               Breg = Z1(E0)
                LDX     #Z1
                LDAA    CHAR1_MSB
                JSR     GET_TBL_VAL
                LDAA    0,X
*               A <- Z1(D0) + Z0(D1) + Z1(E0)    
                ADDA    TEMP_8
                STAA    TEMP_8
*               Breg = Z0(E1)
                LDX     #Z0
                LDAA    CHAR1_LSB
                JSR     GET_TBL_VAL
                LDAA    0,X
*               A <- Z1(D0) + Z0(D1) + Z1(E0) + Z0(E1)    
                ADDA    TEMP_8
* P=P-INT(P/16)*16 = Areg
                ANDA    #$F
* BASIC Line 560
* POKE A0+$21,P
                LDX     PLOT_ADDR
                STAA    $21,X
* BASIC Line 570
* P=Z3(D1+1)+Z1(E1+1)
*               Areg = Z3(D1)          
                LDX     #Z3
                LDAA    CHAR0_LSB 
                JSR     GET_TBL_VAL
                LDAA    0,X
                STAA    TEMP_8
*               Breg = Z1(E1)          
                LDX     #Z1
                LDAA    CHAR1_LSB
                JSR     GET_TBL_VAL
                LDAA    0,X
*               A <- Z3(D1) + Z1(E1)    
                ADDA    TEMP_8
* P=P-INT(P/16)*16 = Areg
                ANDA    #$F
* BASIC Line 580
* POKE A0+$22,P
                LDX     PLOT_ADDR
                STAA    $22,X
* BASIC Line 590
* P=Z3(E0+1)+Z2(E1+1)
*               Areg = Z3(E0)          
                LDX     #Z3
                LDAA    CHAR1_MSB 
                JSR     GET_TBL_VAL
                LDAA    0,X
                STAA    TEMP_8
*               Breg = Z2(E1)          
                LDX     #Z2
                LDAA    CHAR1_LSB
                JSR     GET_TBL_VAL
                LDAA    0,X
*               A <- Z3(E0) + Z2(E1)    
                ADDA    TEMP_8
* P=P-INT(P/16)*16 = Areg
                ANDA    #$F
* BASIC Line 600
* POKE A0+$41,P
                LDX     PLOT_ADDR
                STAA    $41,X
* POKE A0+$40,Z2(E0+1)
                LDX     #Z2
                LDAA    CHAR1_MSB 
                JSR     GET_TBL_VAL
                LDAA    0,X
                LDX     PLOT_ADDR
                STAA    $40,X
* POKE A0+$42,Z3(E1+1)
                LDX     #Z3
                LDAA    CHAR1_LSB
                JSR     GET_TBL_VAL
                LDAA    0,X
                LDX     PLOT_ADDR
                STAA    $42,X
                RTS
*-----------------------------------------------------------------------
* GET_TBL_VAL: テーブルからインデックス指定で値の
* アドレス IXを取得するサブルーチン
* IN: IX=テーブルのベースアドレス
*      A (メモリ変数)=8bitインデックス
* OUT: X=テーブルのアドレス
* USES: A, X, TEMP_IX
*-----------------------------------------------------------------------
GET_TBL_VAL:
                STX     TEMP_IX      ; Xレジスタ(ベースアドレス)を一時保存
                ADDA    TEMP_IX+1    ; ベースアドレスの下位バイトにインデックスを加算
                BCC     NO_CARRY    ; 桁上げがなければ(C=0なら)ジャンプ
                INC     TEMP_IX      ; 桁上げがあった場合(C=1なら)、ベースアドレスの
*                                   ; 上位バイトをインクリメント
NO_CARRY:       STAA    TEMP_IX+1    ; 加算結果(新しい下位バイト)をメモリに書き戻す
                LDX     TEMP_IX      ; 計算後の最終的なアドレスをXレジスタにロード
                RTS