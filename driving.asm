CARW equ 26
CARL equ 40
PMAX equ 4
STEER equ 4
NOBS equ 5

menuTitle db 'DR. DRIVING LITE',0
menuSub db 'CHOOSE A LEVEL',0
menuOpt1 db '1 - HIGHWAY  (LEVEL 1)',0
menuOpt2 db '2 - PARKING  (LEVEL 2)',0
menuHint1 db 'UP=DRIVE DOWN=REVERSE SPACE=BRAKE',0
menuHint2 db 'LEFT/RIGHT=STEER   ESC=BACK/QUIT',0

parkTitle db 'PARKING, LEVEL 2',0
parkSub db 'PARK IN BAY P   ESC=MENU',0
sensorText db 'SENSOR',0
gearPText db 'GEAR D',0
spdPText db 'SPEED 0',0
steerHint db 'L/R: STEER',0
hintUp db 'UP: DRIVE',0
hintDown db 'DOWN: REVERSE',0
hintSpace db 'SPACE: BRAKE',0
tryAgainText db 'TRY AGAIN',0
parkedText db 'PARKED!',0
parkWinText db 'LEVEL COMPLETE',0

pcx dw 0
pcy dw 0
oldPx dw 0
oldPy dw 0
pState db 0
pTimer db 0
pNew db 0
minGap dw 0
cR dw 0
cB dw 0
sensStep db 1
hpSpeed dw 0FFFFh
hpGear db 0FFh
hpStep db 0FFh
litCol db 0
pcBody db 0
pcRoof db 0
pcTail db 0

obsL dw 27,75,171,102,162
obsT dw 118,118,118,94,94
obsR dw 53,101,197,112,172
obsB dw 158,158,158,104,104
pkBody db 01h,04h,0Ah
pkRoof db 09h,0Ch,02h

%macro CRECT 4
    mov ax,[pcx]
    add ax,%1
    mov [x],ax
    mov ax,[pcy]
    add ax,%2
    mov [y],ax
    mov word [w],%3
    mov word [h],%4
    call drawRect
%endmacro

%macro SETCOL 1
    mov byte [color],%1
%endmacro

%macro CONE 2
    RECT %1,%2,10,10,1Bh
    RECT %1+2,%2+2,6,6,0Fh
    RECT %1+3,%2+3,4,4,1Bh
%endmacro

menu:

    mov word [drawSeg],0A000h
    call flushKeys

    RECT 0,0,320,200,13h
    RECT 0,24,320,26,0Ch
    RECT 0,24,320,2,0Dh
    RECT 0,48,320,2,11h
    TEXT 4,12,0Fh,menuTitle
    TEXT 7,13,07h,menuSub

    RECT 40,72,240,32,07h
    RECT 42,74,236,28,00h
    RECT 40,120,240,32,07h
    RECT 42,122,236,28,00h
    TEXT 10,9,0Ah,menuOpt1
    TEXT 16,9,0Bh,menuOpt2

    TEXT 20,3,0Eh,menuHint1
    TEXT 22,4,07h,menuHint2

menuWait:

    xor ah,ah
    int 16h

    cmp al,'1'
    jne menuNot1
    jmp near startHighway

menuNot1:

    cmp al,'2'
    jne menuNot2
    jmp near startParking

menuNot2:

    cmp ah,01h
    jne menuWait

    mov ax,0003h
    int 10h
    mov ax,4C00h
    int 21h

flushKeys:

    push ax

flushLoop:

    mov ah,01h
    int 16h
    jz flushDone
    xor ah,ah
    int 16h
    jmp flushLoop

flushDone:

    pop ax
    ret

startHighway:

    call resetHighway
    mov word [drawSeg],0A000h
    call drawScene
    call drawStaticText
    call saveBackground
    jmp near gameStart

resetHighway:

    mov word [speed],0
    mov byte [lane],1
    mov byte [gear],0
    mov byte [braking],0
    mov byte [quitFlag],0
    mov byte [laneChanged],0
    mov byte [crashTimer],0
    mov byte [gameOver],0
    mov word [gameMsg],0
    mov byte [endWait],0
    mov word [dist],0
    mov word [distAcc],0
    mov word [score],0
    mov byte [scoreAcc],0
    mov word [timeLeft],60
    mov byte [tickCount],0
    mov word [fuelPx],52
    mov word [fuelAcc],0
    mov byte [topDirty],0
    mov byte [barDirty],0
    mov byte [fuelDirty],0
    mov word [bonnetCX],160
    mov word [hudSpeed],0FFFFh
    mov byte [hudLane],0FFh
    mov byte [hudGear],0FFh
    mov word [carYs],92
    mov word [carYs+2],12
    mov word [carYs+4],-68
    ret

startParking:

    mov word [drawSeg],0A000h
    RECT 0,0,320,200,00h
    call drawParkStatic

    mov word [drawSeg],BGSEG
    call drawLot
    mov word [drawSeg],0A000h

    call resetParking
    xor ah,ah
    int 1Ah
    mov [lastTick],dx
    call flushKeys
    jmp near parkLoop

resetParking:

    mov word [speed],0
    mov byte [gear],0
    mov byte [braking],0
    mov byte [quitFlag],0
    mov byte [pState],0
    mov byte [pTimer],0
    mov byte [pNew],0
    mov word [pcx],240
    mov word [pcy],44
    mov word [hpSpeed],0FFFFh
    mov byte [hpGear],0FFh
    mov byte [hpStep],0FFh
    ret

parkLoop:

    call waitTick
    cmp byte [pState],0
    je parkPlay
    jmp near parkWaiting

parkPlay:

    mov ax,[pcx]
    mov [oldPx],ax
    mov ax,[pcy]
    mov [oldPy],ax

    call processKeysP
    cmp byte [quitFlag],1
    jne parkGo
    jmp near menu

parkGo:

    call updateSpeedP
    call moveP
    call calcGap
    cmp word [minGap],0
    jge parkNoHit

    mov ax,[oldPx]
    mov [pcx],ax
    mov ax,[oldPy]
    mov [pcy],ax
    mov word [speed],0
    mov byte [braking],0
    call calcGap
    mov byte [pState],1
    mov byte [pTimer],0
    mov byte [pNew],1
    jmp parkDraw

parkNoHit:

    call checkParked

parkDraw:

    call computeStep
    call beginFrameP
    call drawPlayer
    call endFrameP
    call drawParkHud
    call drawParkSensor

    cmp byte [pNew],0
    je parkBack
    mov byte [pNew],0
    call showParkMsg

parkBack:

    jmp near parkLoop

parkWaiting:

    cmp byte [pState],1
    jne parkEnded

    call flushKeys
    inc byte [pTimer]
    cmp byte [pTimer],CRASHTIME
    jb parkWaitBack
    call resetParking

parkWaitBack:

    jmp near parkLoop

parkEnded:

    cmp byte [pTimer],27
    jae parkEndKey
    inc byte [pTimer]
    call flushKeys
    jmp near parkLoop

parkEndKey:

    mov ah,01h
    int 16h
    jnz parkEndGot
    jmp near parkLoop

parkEndGot:

    xor ah,ah
    int 16h
    jmp near menu

processKeysP:

pkLoop:

    mov ah,01h
    int 16h
    jnz pkGot
    ret

pkGot:

    xor ah,ah
    int 16h

    cmp ah,48h
    je pkUp
    cmp ah,50h
    je pkDown
    cmp ah,39h
    je pkSpace
    cmp ah,4Bh
    je pkLeft
    cmp ah,4Dh
    je pkRight
    cmp ah,01h
    je pkEsc
    jmp pkLoop

pkUp:

    mov byte [braking],0
    cmp byte [gear],1
    jne pkAccel
    cmp word [speed],0
    jne pkUpSlow
    mov byte [gear],0
    jmp pkAccel

pkUpSlow:

    dec word [speed]
    jmp pkLoop

pkDown:

    cmp byte [gear],1
    je pkAccel2
    cmp word [speed],0
    jne pkLoop
    mov byte [gear],1
    jmp pkLoop

pkAccel2:

    mov byte [braking],0

pkAccel:

    mov ax,[speed]
    inc ax
    cmp ax,PMAX
    jbe pkAccelSet
    mov ax,PMAX

pkAccelSet:

    mov [speed],ax
    jmp pkLoop

pkSpace:

    mov byte [braking],1
    jmp pkLoop

pkLeft:

    cmp word [speed],0
    je pkLoop
    sub word [pcx],STEER
    jmp pkLoop

pkRight:

    cmp word [speed],0
    je pkLoop
    add word [pcx],STEER
    jmp pkLoop

pkEsc:

    mov byte [quitFlag],1
    ret

updateSpeedP:

    cmp byte [braking],0
    je uspDone
    cmp word [speed],0
    je uspStop
    dec word [speed]
    cmp word [speed],0
    jne uspDone

uspStop:

    mov byte [braking],0

uspDone:

    ret

moveP:

    mov ax,[speed]
    cmp ax,0
    je mpClamp
    cmp byte [gear],1
    je mpRev
    sub [pcy],ax
    jmp mpClamp

mpRev:

    add [pcy],ax

mpClamp:

    cmp word [pcx],6
    jge mpX2
    mov word [pcx],6
    jmp mpStop

mpX2:

    cmp word [pcx],288
    jle mpY1
    mov word [pcx],288
    jmp mpStop

mpY1:

    cmp word [pcy],28
    jge mpY2
    mov word [pcy],28
    jmp mpStop

mpY2:

    cmp word [pcy],126
    jle mpDone
    mov word [pcy],126

mpStop:

    mov word [speed],0
    mov byte [braking],0

mpDone:

    ret

calcGap:

    push ax
    push bx
    push cx
    push dx
    push si

    mov word [minGap],7FFFh
    mov ax,[pcx]
    add ax,CARW
    mov [cR],ax
    mov ax,[pcy]
    add ax,CARL
    mov [cB],ax
    xor si,si

cgLoop:

    mov bx,si
    shl bx,1

    mov ax,[obsL+bx]
    sub ax,[cR]
    mov dx,[pcx]
    sub dx,[obsR+bx]
    cmp ax,dx
    jge cgH
    mov ax,dx

cgH:

    mov cx,[obsT+bx]
    sub cx,[cB]
    mov dx,[pcy]
    sub dx,[obsB+bx]
    cmp cx,dx
    jge cgV
    mov cx,dx

cgV:

    cmp ax,cx
    jge cgBest
    mov ax,cx

cgBest:

    cmp ax,[minGap]
    jge cgNext
    mov [minGap],ax

cgNext:

    inc si
    cmp si,NOBS
    jb cgLoop

    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret

computeStep:

    mov ax,[minGap]
    mov byte [sensStep],1
    cmp ax,24
    jge csDone
    mov byte [sensStep],2
    cmp ax,12
    jge csDone
    mov byte [sensStep],3

csDone:

    ret

checkParked:

    cmp word [speed],0
    jne cpNo
    cmp word [pcx],114
    jb cpNo
    cmp word [pcx],134
    ja cpNo
    cmp word [pcy],110
    jb cpNo
    cmp word [pcy],126
    ja cpNo
    mov byte [pState],2
    mov byte [pTimer],0
    mov byte [pNew],1

cpNo:

    ret

copyLot:

    push ds
    push es
    mov ds,ax
    mov es,bx
    mov si,7680
    mov di,7680
    mov cx,23040
    cld
    rep movsw
    pop es
    pop ds
    ret

beginFrameP:

    mov ax,BGSEG
    mov bx,BACKSEG
    call copyLot
    mov word [drawSeg],BACKSEG
    ret

endFrameP:

    call waitRetrace
    mov ax,BACKSEG
    mov bx,0A000h
    call copyLot
    mov word [drawSeg],0A000h
    ret

drawPlayer:

    mov byte [pcBody],0Ch
    mov byte [pcRoof],0Dh
    mov byte [pcTail],04h
    cmp byte [gear],1
    jne dpDraw
    mov byte [pcTail],0Fh

dpDraw:

    call drawCarTop
    ret

drawCarTop:

    push ax

    mov al,[pcBody]
    mov [color],al
    CRECT 0,0,CARW,CARL

    SETCOL 00h
    CRECT -3,6,3,10
    CRECT CARW,6,3,10
    CRECT -3,26,3,10
    CRECT CARW,26,3,10

    SETCOL 0Bh
    CRECT 3,8,20,8
    CRECT 3,29,20,6

    mov al,[pcRoof]
    mov [color],al
    CRECT 3,17,20,11

    SETCOL 0Eh
    CRECT 1,1,6,3
    CRECT 19,1,6,3

    mov al,[pcTail]
    mov [color],al
    CRECT 1,36,6,3
    CRECT 19,36,6,3

    pop ax
    ret

drawLot:

    RECT 0,24,320,144,08h
    RECT 0,24,320,2,07h
    RECT 0,166,320,2,07h
    RECT 0,24,2,144,07h
    RECT 318,24,2,144,07h

    mov bx,24

dlDash:

    mov [x],bx
    mov word [y],64
    mov word [w],18
    mov word [h],2
    mov byte [color],0Eh
    call drawRect
    add bx,40
    cmp bx,300
    jb dlDash

    RECT 114,110,46,56,1Ch
    RECT 16,108,2,58,0Fh
    RECT 64,108,2,58,0Fh
    RECT 112,108,2,58,0Ah
    RECT 160,108,2,58,0Ah
    RECT 208,108,2,58,0Fh
    RECT 256,108,2,58,0Fh
    RECT 304,108,2,58,0Fh
    RECT 114,108,46,2,0Ah

    RECT 128,128,4,22,0Fh
    RECT 128,128,14,4,0Fh
    RECT 128,138,14,4,0Fh
    RECT 138,128,4,14,0Fh

    xor si,si

dlCars:

    mov bx,si
    shl bx,1
    mov ax,[obsL+bx]
    mov [pcx],ax
    mov ax,[obsT+bx]
    mov [pcy],ax
    mov al,[pkBody+si]
    mov [pcBody],al
    mov al,[pkRoof+si]
    mov [pcRoof],al
    mov byte [pcTail],04h
    call drawCarTop
    inc si
    cmp si,3
    jb dlCars

    CONE 102,94
    CONE 162,94
    ret

drawParkStatic:

    RECT 0,0,320,24,13h
    RECT 0,23,320,1,0Ch
    TEXT 1,12,0Eh,parkTitle
    TEXT 2,8,07h,parkSub

    RECT 0,168,320,32,13h
    RECT 0,168,320,1,08h
    TEXT 21,13,0Fh,sensorText
    RECT 100,178,112,18,07h
    RECT 102,180,108,14,00h
    TEXT 22,27,0Ah,hintUp
    TEXT 23,27,0Eh,hintDown
    TEXT 24,27,0Bh,hintSpace
    ret

drawParkHud:

    mov ax,[speed]
    cmp ax,[hpSpeed]
    jne dphDo
    mov al,[gear]
    cmp al,[hpGear]
    jne dphDo
    ret

dphDo:

    mov ax,[speed]
    mov [hpSpeed],ax
    mov al,[gear]
    mov [hpGear],al

    RECT 0,172,98,28,13h
    mov byte [gearPText+5],'D'
    cmp byte [gear],0
    je dphG
    mov byte [gearPText+5],'R'

dphG:

    mov al,[speed]
    add al,'0'
    mov [spdPText+6],al
    TEXT 22,1,0Eh,gearPText
    TEXT 23,1,0Bh,spdPText
    TEXT 24,1,07h,steerHint
    ret

drawParkSensor:

    push si

    mov al,[sensStep]
    cmp al,[hpStep]
    jne dpsDo
    pop si
    ret

dpsDo:

    mov [hpStep],al
    mov al,0Ah
    cmp byte [sensStep],2
    jb dpsCol
    mov al,0Eh
    je dpsCol
    mov al,04h

dpsCol:

    mov [litCol],al
    xor si,si

dpsLoop:

    mov ax,si
    mov cx,38
    mul cx
    add ax,104
    mov [x],ax
    mov word [y],182
    mov word [w],34
    mov word [h],10

    mov al,[litCol]
    mov bx,si
    inc bx
    cmp bl,[sensStep]
    jbe dpsDraw
    mov al,08h

dpsDraw:

    mov [color],al
    call drawRect

    inc si
    cmp si,3
    jb dpsLoop

    pop si
    ret

showParkMsg:

    mov word [drawSeg],0A000h
    RECT 76,64,168,56,0Fh
    RECT 78,66,164,52,00h

    cmp byte [pState],2
    je spmWin

    TEXT 9,17,0Ch,crashText
    TEXT 11,15,0Fh,tryAgainText
    ret

spmWin:

    TEXT 9,16,0Ah,parkedText
    TEXT 11,13,0Eh,parkWinText
    TEXT 13,13,0Fh,anyKeyText
    ret