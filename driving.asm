[org 0x0100]

jmp start

; ==========================================
; DR. DRIVING LITE - FINAL PROGRAM
; NASM 8086 | DOSBOX | VGA MODE 13H
;
; MENU:     1 = Highway (Phase 2)   2 = Parking (Phase 3)   ESC = quit
; HIGHWAY:  UP = speed up, SPACE = brake,
;           LEFT / RIGHT = change lane, ESC = back to menu
; PARKING:  UP = drive forward, DOWN (at speed 0) = reverse gear,
;           then DOWN = reverse, SPACE = brake,
;           LEFT / RIGHT = steer (only while moving), ESC = back to menu
; ==========================================

; ---------- Drawing variables ----------
x dw 0
y dw 0
w dw 0
h dw 0
color db 0
rowCount dw 0
drawSeg dw 0A000h           ; where drawRect draws (screen or hidden buffer)

; ---------- Road variables ----------
roadY dw 0
roadHalf dw 0

; ---------- Bonnet variables ----------
colX dw 0
bTop dw 0
bonnetCX dw 160             ; centre column of your bonnet (follows your lane)

; ---------- Ring (circle) variables ----------
ringCX dw 0
ringCY dw 0
ringRo dw 0
ringRi dw 0
ringRo2 dw 0
ringRi2 dw 0
ringY dw 0
ringDy dw 0
ringDy2 dw 0
ringOx dw 0
ringIx dw 0
ringColor db 0

; ---------- Slanted bar (arms) variables ----------
slX0 dw 0
slY0 dw 0
slX1 dw 0
slY1 dw 0
slW dw 0
slY dw 0

; ---------- Building variables ----------
bdX   dw 0
bdY   dw 0
bdW   dw 0
bdH   dw 0
bdClr db 0
bdWin dw 0
bdGap dw 0
bdWx  dw 0
bdWy  dw 0

; ---------- Text ----------
textColor db 0Fh
distText db 'DIST 0000 / 1000 m',0
scoreText db 'SCORE 0000',0
timeText db 'Time',0
speedText db '078',0
kmhText db 'km/h',0
fuelText db 'FUEL',0
emptyText db 'E',0
fullText db 'F',0
gearText db 'D',0
laneText db 'LANE',0

crashText db 'CRASH!',0

gameOverText db 'GAME OVER',0
noFuelText db 'FUEL FINISHED',0
timeUpText db 'TIME UP',0
finishText db 'LEVEL FINISHED',0
anyKeyText db 'PRESS ANY KEY',0
; ---------- Game state ----------
speed    dw 0
lane     db 1          ; 0 = left, 1 = middle, 2 = right
gear     db 0          ; 0 = forward, 1 = reverse
braking  db 0
quitFlag db 0
lastTick dw 0
laneChanged db 0
crashTimer db 0
gameOver db 0               ; 0 = playing, 1 = just ended, 2 = ended
gameMsg  dw 0               ; text shown when the game ends
endWait  db 0               ; ticks since the level ended (keys ignored at first)

dist     dw 0               ; metres driven
distAcc  dw 0
score    dw 0
scoreAcc db 0
timeLeft dw 60              ; seconds left
tickCount db 0
fuelPx   dw 52              ; fuel bar width in pixels (52 = full)
fuelAcc  dw 0
topDirty db 0               ; something needs redrawing
barDirty db 0
fuelDirty db 0
barH     dw 0

MAXSPEED equ 120
ACCEL    equ 4
BRAKE    equ 3
CRASHTIME equ 36            ; frames the CRASH! message stays (about 2 s)
CYCLE    equ 240            ; traffic cycle: bigger = more gap between cars
PENALTY  equ 30             ; score lost in a crash

; ---------- Hidden memory buffers ----------
BGSEG   equ 5000h           ; clean copy of the scene
BACKSEG equ 6000h           ; frame being built

; ---------- HUD cache (redraw only on change) ----------
hudSpeed dw 0FFFFh
hudLane  db 0FFh
hudGear  db 0FFh

; ---------- Traffic ----------
carYs     dw 92,12,-68      ; distance of each car (92 = horizon, <92 = waiting)
carLanes  db 0,1,2          ; left, middle, right
carBodies db 01h,03h,04h    ; blue, cyan, red
carRoofs  db 09h,0Ah,0Ch    ; roof colours

carY    dw 0                ; the car being drawn right now
carX    dw 0
carW    dw 0
carQ    dw 0
carU    dw 0
carBH   dw 0
carLane dw 0
carBody db 0
carRoof db 0

; ==========================================
; MACROS
; ==========================================

; RECT x,y,w,h,color
%macro RECT 5
    mov word [x],%1
    mov word [y],%2
    mov word [w],%3
    mov word [h],%4
    mov byte [color],%5
    call drawRect
%endmacro

; RING cx,cy,outerRadius,innerRadius,color  (inner=0 -> filled disc)
%macro RING 5
    mov word [ringCX],%1
    mov word [ringCY],%2
    mov word [ringRo],%3
    mov word [ringRi],%4
    mov byte [ringColor],%5
    call drawRing
%endmacro

; SLANT xBottom,yBottom,xTop,yTop,width,color  (x = left edge)
%macro SLANT 6
    mov word [slX0],%1
    mov word [slY0],%2
    mov word [slX1],%3
    mov word [slY1],%4
    mov word [slW],%5
    mov byte [color],%6
    call slant
%endmacro

; TEXT row,col,color,label
%macro TEXT 4
    mov dh,%1
    mov dl,%2
    mov byte [textColor],%3
    mov si,%4
    call printText
%endmacro

; SETPAL index,r,g,b  (6-bit values 0-63)
%macro SETPAL 4
    mov dx,03C8h
    mov al,%1
    out dx,al
    inc dx
    mov al,%2
    out dx,al
    mov al,%3
    out dx,al
    mov al,%4
    out dx,al
%endmacro

; BUILD x,y,w,h,color,windowSize,windowGap
%macro BUILD 7
    mov word [bdX],%1
    mov word [bdY],%2
    mov word [bdW],%3
    mov word [bdH],%4
    mov byte [bdClr],%5
    mov word [bdWin],%6
    mov word [bdGap],%7
    call drawBuilding
%endmacro


; ==========================================
; MAIN PROGRAM
; ==========================================

start:

    mov ax,0013h
    int 10h

    call setPalette
    jmp near menu


; ==========================================
; DRAW THE WHOLE SCENE (drawn on the screen)
; ==========================================

drawScene:

    ; ---------- sky and grass ----------
    RECT 0,0,320,88,09h
    RECT 0,88,320,90,02h

    ; ---------- buildings, left side ----------
    BUILD 130,80,10,14,17h,2,3
    BUILD 118,90,12,10,19h,2,3
    BUILD 104,72,14,35,18h,3,3
    BUILD 88,96,16,19,17h,3,4
    BUILD 68,62,20,63,19h,4,4
    BUILD 44,108,24,29,18h,4,5
    BUILD 16,45,28,106,17h,5,5
    BUILD 0,122,16,37,19h,4,4

    ; ---------- buildings, right side ----------
    BUILD 180,80,10,14,17h,2,3
    BUILD 190,90,12,10,19h,2,3
    BUILD 202,72,14,35,18h,3,3
    BUILD 216,96,16,19,17h,3,4
    BUILD 232,62,20,63,19h,4,4
    BUILD 252,108,24,29,18h,4,5
    BUILD 276,45,28,106,17h,5,5
    BUILD 304,122,16,37,19h,4,4

    ; ---------- road ----------
    mov word [roadY],88
    mov word [roadHalf],18

roadLoop:

    mov ax,160
    sub ax,[roadHalf]
    mov [x],ax
    mov ax,[roadHalf]
    shl ax,1
    mov [w],ax
    mov ax,[roadY]
    mov [y],ax
    mov word [h],1
    mov byte [color],08h
    call drawRect

    ; left white edge
    mov ax,160
    sub ax,[roadHalf]
    mov [x],ax
    mov word [w],3
    mov byte [color],0Fh
    call drawRect

    ; right white edge
    mov ax,160
    add ax,[roadHalf]
    sub ax,3
    mov [x],ax
    mov word [w],3
    call drawRect

    inc word [roadY]
    add word [roadHalf],2

    cmp word [roadHalf],145
    jbe roadContinue
    mov word [roadHalf],145

roadContinue:

    cmp word [roadY],171
    jb roadLoop

    ; ---------- lane dividers ----------
    RECT 153,108,3,7,0Fh
    RECT 145,124,3,8,0Fh
    RECT 135,142,4,9,0Fh
    RECT 125,160,5,10,0Fh

    RECT 167,108,3,7,0Fh
    RECT 175,124,3,8,0Fh
    RECT 185,142,4,9,0Fh
    RECT 195,160,5,10,0Fh

    ; ---------- orange bonnet (centred on bonnetCX) ----------
    mov word [colX],0

bonnetCol:

    mov ax,[colX]
    sub ax,[bonnetCX]
    jns bonnetPos
    neg ax

bonnetPos:

    mul ax
    xor dx,dx
    mov bx,900
    div bx
    add ax,140
    cmp ax,168
    jbe bonnetTopOK
    mov ax,168
bonnetTopOK:
    mov [bTop],ax

    ; orange body
    mov ax,[colX]
    mov [x],ax
    mov ax,[bTop]
    mov [y],ax
    mov ax,168
    sub ax,[bTop]
    mov [h],ax
    mov word [w],1
    mov byte [color],0Ch
    call drawRect

    ; dark shade at base
    cmp word [bTop],162
    jae bonnetNoShade

    mov ax,[colX]
    mov [x],ax
    mov word [y],163
    mov word [h],5
    mov word [w],1
    mov byte [color],11h
    call drawRect

bonnetNoShade:

    ; light highlight on the curved edge
    mov ax,[colX]
    mov [x],ax
    mov ax,[bTop]
    mov [y],ax
    mov word [h],2
    mov word [w],1
    mov byte [color],0Dh
    call drawRect

    inc word [colX]
    cmp word [colX],320
    jb bonnetCol

    ; ---------- dashboard ----------
    RECT 0,168,320,32,13h
    RECT 0,168,320,1,08h

    ; ---------- time bar ----------
    call drawTimeBar

    ; ---------- speed box ----------
    RECT 96,171,64,27,07h
    RECT 98,173,60,23,00h
    RECT 96,171,2,2,13h
    RECT 158,171,2,2,13h
    RECT 96,196,2,2,13h
    RECT 158,196,2,2,13h

    ; ---------- fuel gauge ----------
    call drawFuel

    ; ---------- driver's knees ----------
    RECT 246,186,24,2,10h
    RECT 242,188,32,2,10h
    RECT 238,190,38,3,10h
    RECT 236,193,42,7,10h
    RECT 246,186,24,1,15h
    RECT 242,188,3,1,15h

    RECT 288,184,26,2,10h
    RECT 284,186,34,2,10h
    RECT 281,188,39,3,10h
    RECT 279,191,41,9,10h
    RECT 288,184,26,1,15h
    RECT 284,186,3,1,15h

    ; ---------- arms ----------
    SLANT 228,199,252,173,12,12h
    SLANT 310,199,312,173,12,12h
    SLANT 312,172,309,150,8,14h

    ; ---------- steering wheel ----------
    RING 299,178,41,32,00h
    RING 299,178,38,37,08h
    RECT 266,175,22,6,00h
    RING 299,178,12,0,00h
    RING 299,178,10,0,08h
    RING 299,178,5,0,07h

    ; ---------- left forearm + hands ----------
    SLANT 252,172,272,150,8,14h

    RECT 273,141,10,2,14h
    RECT 271,143,14,9,14h
    RECT 273,152,10,2,14h
    RECT 275,144,1,7,16h
    RECT 278,144,1,7,16h
    RECT 281,144,1,7,16h
    RECT 284,147,4,3,14h

    RECT 306,137,10,2,14h
    RECT 304,139,14,9,14h
    RECT 306,148,10,2,14h
    RECT 308,140,1,7,16h
    RECT 311,140,1,7,16h
    RECT 314,140,1,7,16h
    RECT 300,142,4,3,14h

    ret


; ==========================================
; STATIC TEXT (drawn once, saved with background)
; ==========================================

drawStaticText:

    call printTop
    TEXT 4,0,0Fh,timeText
    TEXT 21,22,0Fh,fuelText
    TEXT 24,22,07h,emptyText
    TEXT 24,28,07h,fullText
    TEXT 22,4,07h,laneText
    ret


; ==========================================
; GAME LOOP (HIGHWAY)
; ==========================================

gameStart:

    xor ah,ah
    int 1Ah
    mov [lastTick],dx

gameLoop:

    call waitTick

    cmp byte [gameOver],2       ; level ended: wait for a key -> menu
    jb gamePlayKeys

    cmp byte [endWait],27       ; first ~1.5 s: ignore keys still pressed
    jae gameEndKey
    inc byte [endWait]
    call flushKeys
    jmp gameLoop

gameEndKey:

    mov ah,01h
    int 16h
    jz gameLoop                 ; no key yet
    xor ah,ah
    int 16h
    jmp near menu

gamePlayKeys:

    call processKeys
    cmp byte [quitFlag],1
    jne gamePlaying
    jmp near menu               ; Esc -> back to the menu

gamePlaying:

    cmp byte [laneChanged],0
    je noLaneChange
    mov byte [laneChanged],0
    call redrawScene

noLaneChange:

    call updateSpeed
    call updateStats            ; distance, score, fuel, time
    call moveCars

    call beginFrame             ; hidden buffer = clean background
    call drawCars               ; cars drawn into the hidden buffer
    call endFrame               ; finished picture goes to the screen

    call updateTexts            ; bars, score text, messages
    call checkHud
    jmp gameLoop


; ==========================================
; REDRAW SCENE WITH THE BONNET IN YOUR LANE
; ==========================================

redrawScene:

    mov ax,160
    cmp byte [lane],1
    je bonnetSet
    jb bonnetLeft
    add ax,39
    jmp bonnetSet

bonnetLeft:

    sub ax,39

bonnetSet:

    mov [bonnetCX],ax
    mov word [drawSeg],0A000h
    call drawScene
    call drawStaticText
    call saveBackground
    mov word [hudSpeed],0FFFFh  ; force the HUD to redraw
    ret


; ==========================================
; BUFFER COPYING
; copyBuf: AX = source segment, BX = destination segment,
; CX = number of words (26880 = rows 0-167, the scene)
; ==========================================

copyBuf:

    push ds
    push es
    mov ds,ax
    mov es,bx
    xor si,si
    xor di,di
    cld
    rep movsw
    pop es
    pop ds
    ret

saveBackground:

    mov ax,0A000h
    mov bx,BGSEG
    mov cx,26880                ; 168 rows * 320 / 2 words
    call copyBuf
    ret

beginFrame:

    mov ax,BGSEG
    mov bx,BACKSEG
    mov cx,26880                ; 168 rows * 320 / 2 words
    call copyBuf
    mov word [drawSeg],BACKSEG
    ret

endFrame:

    call waitRetrace
    mov ax,BACKSEG
    mov bx,0A000h
    mov cx,26880                ; 168 rows * 320 / 2 words
    call copyBuf
    mov word [drawSeg],0A000h
    ret

waitRetrace:

    push ax
    push dx
    mov dx,03DAh

wr1:
    in al,dx
    test al,8
    jnz wr1

wr2:
    in al,dx
    test al,8
    jz wr2

    pop dx
    pop ax
    ret


; ==========================================
; TRAFFIC - moves at a fixed pace, whatever your speed
; ==========================================

moveCars:

    call stepCars
    call stepCars
    ret

stepCars:

    push ax
    push bx
    push si
    xor si,si

stepLoop:

    mov bx,si
    shl bx,1
    inc word [carYs+bx]
    cmp word [carYs+bx],140
    jle stepNext

    sub word [carYs+bx],CYCLE   ; wait far away before coming again

    mov al,[carLanes+si]        ; was it in OUR lane?
    cmp al,[lane]
    jne stepNext
    call crash

stepNext:

    inc si
    cmp si,3
    jb stepLoop

    pop si
    pop bx
    pop ax
    ret

crash:

    mov word [speed],0
    mov byte [braking],0
    mov byte [crashTimer],CRASHTIME

    mov ax,[score]              ; score = score - PENALTY (not below 0)
    cmp ax,PENALTY
    jae crashSub
    mov ax,PENALTY
crashSub:
    sub ax,PENALTY
    mov [score],ax
    mov byte [topDirty],1
    ret

drawCars:

    xor si,si

drawCarsLoop:

    mov bx,si
    shl bx,1
    mov ax,[carYs+bx]
    cmp ax,92                   ; still waiting off the road?
    jl skipCar
    mov [carY],ax

    mov al,[carLanes+si]
    xor ah,ah
    mov [carLane],ax
    mov al,[carBodies+si]
    mov [carBody],al
    mov al,[carRoofs+si]
    mov [carRoof],al

    call drawCar

skipCar:

    inc si
    cmp si,3
    jb drawCarsLoop
    ret


; ==========================================
; PER-FRAME COUNTERS (no drawing here)
; ==========================================

updateStats:

    ; distance: every 65 speed-units = 1 metre, 5 metres = 1 point
    mov ax,[speed]
    add [distAcc],ax

distLoop:

    cmp word [distAcc],65
    jb distDone
    sub word [distAcc],65
    inc word [dist]
    inc byte [scoreAcc]
    cmp byte [scoreAcc],5
    jb distLoop
    mov byte [scoreAcc],0
    inc word [score]
    jmp distLoop

distDone:

    ; fuel: used faster when driving faster
    mov ax,[speed]
    add ax,4
    add [fuelAcc],ax
    cmp word [fuelAcc],2000
    jb fuelOk
    sub word [fuelAcc],2000
    cmp word [fuelPx],0
    je fuelOk
    dec word [fuelPx]
    mov byte [fuelDirty],1
    cmp word [fuelPx],0
    jne fuelOk
   
    mov word [gameMsg],noFuelText
    mov byte [gameOver],1

fuelOk:

    ; time: 18 ticks = 1 second
    inc byte [tickCount]
    cmp byte [tickCount],18
    jb timeOk
    mov byte [tickCount],0
    dec word [timeLeft]
    mov byte [barDirty],1
    mov byte [topDirty],1
    cmp word [timeLeft],0
    jne timeOk
    mov word [gameMsg],timeUpText
    mov byte [gameOver],1

timeOk:

    ; reached the end of the road
    cmp word [dist],1000
    jb statsDone
    mov word [dist],1000
    mov word [gameMsg],finishText
    mov byte [gameOver],1

statsDone:

    ret


; ==========================================
; DRAW CHANGED TEXT / BARS (after the frame is on screen)
; ==========================================

updateTexts:

    ; crash message
    cmp byte [crashTimer],0
    je utNoCrash
    cmp byte [crashTimer],CRASHTIME
    jne utCrashTick
    mov si,crashText
    call showMessage

utCrashTick:

    dec byte [crashTimer]
    jnz utNoCrash
    call clearMessage

utNoCrash:

    ; time bar
    cmp byte [barDirty],0
    je utNoBar
    mov byte [barDirty],0
    call drawTimeBar
    mov ax,7
    mov bx,43
    mov cx,9
    mov dx,104
    call saveRect

utNoBar:

    ; distance and score text
    cmp byte [gameOver],1
    jne utChkTop
    mov byte [topDirty],1

utChkTop:

    cmp byte [topDirty],0
    je utNoTop
    mov byte [topDirty],0
    RECT 24,8,150,16,09h
    call printTop
    mov ax,24
    mov bx,8
    mov cx,150
    mov dx,16
    call saveRect

utNoTop:

    ; fuel gauge
    cmp byte [fuelDirty],0
    je utNoFuel
    mov byte [fuelDirty],0
    call drawFuel

utNoFuel:
   ; end-of-game message
cmp byte [gameOver],1
jne utDone

; Display GAME OVER for fuel/time endings
mov si,[gameMsg]

cmp word [gameMsg],finishText
je levelFinished

; Display GAME OVER
mov si,gameOverText
call showMessage

; Display the reason below GAME OVER
mov si,[gameMsg]
call showSecondMessage

jmp endMessage

levelFinished:

; Display LEVEL FINISHED
mov si,finishText
call showMessage

endMessage:

TEXT 3,3,0Fh,anyKeyText         ; hint: any key returns to the menu
mov byte [gameOver],2
mov byte [endWait],0
    
utDone:

    ret


; ==========================================
; MESSAGE IN THE SKY (also saved into the background)
; ==========================================

showMessage:                    ; SI = text

    push si
    RECT 120,48,80,8,09h
    pop si
    mov byte [textColor],0Eh
    mov dh,6
    mov dl,15
    call printText
    mov ax,120
    mov bx,48
    mov cx,80
    mov dx,8
    call saveRect
    ret
  

  showSecondMessage:

    push si

    RECT 120,60,100,8,09h

    pop si

    mov byte [textColor],0Eh
    mov dh,8
    mov dl,15
    call printText

    mov ax,120
    mov bx,60
    mov cx,100
    mov dx,8
    call saveRect

    ret


clearMessage:

    RECT 120,48,80,8,09h
    mov ax,120
    mov bx,48
    mov cx,80
    mov dx,8
    call saveRect
    ret


; ==========================================
; COPY A RECTANGLE FROM THE SCREEN INTO THE BACKGROUND
; in: AX = x, BX = y, CX = width, DX = height
; ==========================================

saveRect:

    push ax
    push bx
    push cx
    push dx
    push si
    push di
    push ds
    push es
    cld

    mov di,ax
    mov ax,bx
    shl ax,8
    shl bx,6
    add ax,bx
    add di,ax                   ; di = y*320 + x
    mov si,di

    mov ax,0A000h
    mov ds,ax
    mov ax,BGSEG
    mov es,ax

srRow:

    push si
    push di
    push cx
    rep movsb
    pop cx
    pop di
    pop si
    add si,320
    add di,320
    dec dx
    jnz srRow

    pop es
    pop ds
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax
    ret


; ==========================================
; DISTANCE / SCORE TEXT
; ==========================================

printTop:

    mov ax,[dist]
    mov di,distText+5
    call numToText
    mov ax,[score]
    mov di,scoreText+6
    call numToText
    TEXT 1,3,0Fh,distText
    TEXT 2,3,0Eh,scoreText
    ret

; AX = number (0-9999), DI = address of 4 characters to fill
numToText:

    push ax
    push bx
    push cx
    push dx
    push di
    add di,3
    mov bx,10
    mov cx,4

numLoop:

    xor dx,dx
    div bx
    add dl,'0'
    mov [di],dl
    dec di
    loop numLoop

    pop di
    pop dx
    pop cx
    pop bx
    pop ax
    ret


; ==========================================
; TIME BAR - height = timeLeft * 5 / 3  (60 s = 100 px)
; ==========================================

drawTimeBar:

    RECT 7,43,9,104,07h
    RECT 9,45,5,100,00h

    mov ax,[timeLeft]
    mov bx,5
    mul bx
    xor dx,dx
    mov bx,3
    div bx
    mov [barH],ax
    cmp ax,0
    je tbDone

    mov word [x],9
    mov bx,145
    sub bx,ax
    mov [y],bx
    mov word [w],5
    mov [h],ax
    mov byte [color],04h
    call drawRect

tbDone:

    ret


; ==========================================
; FUEL GAUGE - bar width = fuelPx (52 = full)
; ==========================================

drawFuel:

    RECT 174,178,58,14,07h
    RECT 176,180,54,10,00h

    mov ax,[fuelPx]
    cmp ax,0
    je fuelDone

    mov word [x],177
    mov word [y],182
    mov [w],ax
    mov word [h],6
    mov byte [color],0Ah        ; green
    cmp ax,13
    jae fuelDraw
    mov byte [color],04h        ; red when nearly empty

fuelDraw:

    call drawRect

fuelDone:

    ret


; ==========================================
; DRAW ONE CAR (front view)
; Everything is sized from the width, so the car
; grows smoothly as it comes closer.
; ==========================================

drawCar:

    push ax
    push bx
    push dx

    ; width = d/2 + 5   (d = carY - 88)
    mov ax,[carY]
    sub ax,88
    mov bx,ax
    shr ax,1
    add ax,5
    mov [carW],ax

    ; lane centre = 160 +/- d*3/4
    mov ax,bx
    mov dx,3
    mul dx
    shr ax,2
    mov dx,160
    cmp word [carLane],0
    je carLeft
    cmp word [carLane],2
    je carRight
    jmp carCentre

carLeft:

    sub dx,ax
    jmp carCentre

carRight:

    add dx,ax

carCentre:

    mov ax,[carW]
    shr ax,1
    sub dx,ax
    mov [carX],dx               ; left edge

    ; q = width/4 + 1  (roof height)
    mov ax,[carW]
    shr ax,2
    inc ax
    mov [carQ],ax

    ; u = width/6 + 1  (wheel and light width)
    mov ax,[carW]
    xor dx,dx
    mov bx,6
    div bx
    inc ax
    mov [carU],ax

    ; body height = width - q + 1
    mov ax,[carW]
    sub ax,[carQ]
    inc ax
    mov [carBH],ax

    ; body
    mov ax,[carX]
    mov [x],ax
    mov ax,[carY]
    sub ax,[carBH]
    mov [y],ax
    mov ax,[carW]
    mov [w],ax
    mov ax,[carBH]
    mov [h],ax
    mov al,[carBody]
    mov [color],al
    call drawRect

    ; roof
    mov ax,[carX]
    add ax,[carU]
    mov [x],ax
    mov ax,[carY]
    sub ax,[carBH]
    sub ax,[carQ]
    mov [y],ax
    mov ax,[carW]
    sub ax,[carU]
    sub ax,[carU]
    mov [w],ax
    mov ax,[carQ]
    mov [h],ax
    mov al,[carRoof]
    mov [color],al
    call drawRect

    ; window
    mov ax,[carX]
    add ax,[carU]
    inc ax
    mov [x],ax
    mov ax,[carY]
    sub ax,[carBH]
    sub ax,[carQ]
    inc ax
    mov [y],ax
    mov ax,[carW]
    sub ax,[carU]
    sub ax,[carU]
    sub ax,2
    mov [w],ax
    mov ax,[carQ]
    dec ax
    mov [h],ax
    mov byte [color],0Bh
    call drawRect

    ; left wheel
    mov ax,[carX]
    mov [x],ax
    mov ax,[carY]
    sub ax,[carQ]
    mov [y],ax
    mov ax,[carU]
    mov [w],ax
    mov ax,[carQ]
    mov [h],ax
    mov byte [color],00h
    call drawRect

    ; right wheel
    mov ax,[carX]
    add ax,[carW]
    sub ax,[carU]
    mov [x],ax
    call drawRect

    ; left headlight
    mov ax,[carX]
    add ax,[carU]
    mov [x],ax
    mov ax,[carY]
    sub ax,[carBH]
    add ax,2
    mov [y],ax
    mov ax,[carU]
    mov [w],ax
    mov [h],ax
    mov byte [color],0Eh
    call drawRect

    ; right headlight
    mov ax,[carX]
    add ax,[carW]
    sub ax,[carU]
    sub ax,[carU]
    mov [x],ax
    call drawRect

    pop dx
    pop bx
    pop ax
    ret


; ==========================================
; DRAW RECTANGLE ROUTINE (clips to screen)
; draws into the segment stored in [drawSeg]
; ==========================================

drawRect:

    push ax
    push bx
    push cx
    push dx
    push si
    push di
    push es

    mov ax,[drawSeg]
    mov es,ax

    cld

    cmp word [h],0
    je rectDone
    cmp word [w],0
    je rectDone
    cmp word [x],320
    jae rectDone
    cmp word [y],200
    jae rectDone

    mov ax,[x]
    add ax,[w]
    cmp ax,320
    jbe widthOK

    mov ax,320
    sub ax,[x]
    mov [w],ax

widthOK:

    mov ax,[y]
    add ax,[h]
    cmp ax,200
    jbe heightOK

    mov ax,200
    sub ax,[y]
    mov [h],ax

heightOK:

    mov ax,[h]
    mov [rowCount],ax

    mov si,[y]

rectRow:

    mov ax,si
    mov bx,320
    mul bx

    add ax,[x]
    mov di,ax

    mov al,[color]
    mov cx,[w]

    rep stosb

    inc si

    dec word [rowCount]
    jnz rectRow

rectDone:

    pop es
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax

    ret


; ==========================================
; INTEGER SQUARE ROOT
; in: AX = n    out: AX = floor(sqrt(n))
; ==========================================

isqrt:

    push bx
    push cx
    push dx

    mov bx,ax
    xor cx,cx

isqrtNext:

    mov ax,cx
    inc ax
    mul ax
    cmp ax,bx
    ja isqrtDone
    inc cx
    jmp isqrtNext

isqrtDone:

    mov ax,cx

    pop dx
    pop cx
    pop bx

    ret


; ==========================================
; DRAW RING / DISC ROUTINE
; ==========================================

drawRing:

    push ax
    push bx
    push dx

    mov ax,[ringRo]
    mul ax
    mov [ringRo2],ax

    mov ax,[ringRi]
    mul ax
    mov [ringRi2],ax

    mov ax,[ringCY]
    sub ax,[ringRo]
    mov [ringY],ax

ringRow:

    cmp word [ringY],200
    jl ringBodyOK
    jmp near ringEnd

ringBodyOK:

    mov ax,[ringY]
    sub ax,[ringCY]
    jns ringAbs
    neg ax

ringAbs:

    mov [ringDy],ax
    mul ax
    mov [ringDy2],ax

    mov ax,[ringRo2]
    sub ax,[ringDy2]
    call isqrt
    mov [ringOx],ax

    mov word [ringIx],0
    mov ax,[ringDy]
    cmp ax,[ringRi]
    jae ringDraw

    mov ax,[ringRi2]
    sub ax,[ringDy2]
    call isqrt
    mov [ringIx],ax

ringDraw:

    mov ax,[ringY]
    mov [y],ax
    mov word [h],1
    mov al,[ringColor]
    mov [color],al

    cmp word [ringIx],0
    je ringSolid

    mov ax,[ringCX]
    sub ax,[ringOx]
    mov [x],ax
    mov ax,[ringOx]
    sub ax,[ringIx]
    mov [w],ax
    call drawRect

    mov ax,[ringCX]
    add ax,[ringIx]
    inc ax
    mov [x],ax
    mov ax,[ringOx]
    sub ax,[ringIx]
    mov [w],ax
    call drawRect

    jmp ringNext

ringSolid:

    mov ax,[ringCX]
    sub ax,[ringOx]
    mov [x],ax
    mov ax,[ringOx]
    shl ax,1
    inc ax
    mov [w],ax
    call drawRect

ringNext:

    inc word [ringY]
    mov ax,[ringCY]
    add ax,[ringRo]
    cmp [ringY],ax
    jg ringEnd
    jmp near ringRow

ringEnd:

    pop dx
    pop bx
    pop ax
    ret


; ==========================================
; DRAW BUILDING ROUTINE
; ==========================================

drawBuilding:

    push ax
    push bx

    mov ax,[bdX]
    mov [x],ax
    mov ax,[bdY]
    mov [y],ax
    mov ax,[bdW]
    mov [w],ax
    mov ax,[bdH]
    mov [h],ax
    mov al,[bdClr]
    mov [color],al
    call drawRect

    mov ax,[bdY]
    add ax,3
    mov [bdWy],ax

bdRowLoop:

    mov ax,[bdWy]
    add ax,[bdWin]
    mov bx,[bdY]
    add bx,[bdH]
    cmp ax,bx
    jb bdRowBody
    jmp near bdDone

bdRowBody:

    mov ax,[bdX]
    add ax,2
    mov [bdWx],ax

bdColLoop:

    mov ax,[bdWx]
    add ax,[bdWin]
    mov bx,[bdX]
    add bx,[bdW]
    dec bx
    cmp ax,bx
    ja bdNextRow

    mov ax,[bdWx]
    mov [x],ax
    mov ax,[bdWy]
    mov [y],ax
    mov ax,[bdWin]
    mov [w],ax
    mov [h],ax
    mov byte [color],1Ah
    call drawRect

    mov ax,[bdWin]
    add ax,[bdGap]
    add [bdWx],ax
    jmp bdColLoop

bdNextRow:

    mov ax,[bdWin]
    add ax,[bdGap]
    add [bdWy],ax
    jmp near bdRowLoop

bdDone:

    pop bx
    pop ax
    ret


; ==========================================
; SLANTED BAR ROUTINE (arms)
; ==========================================

slant:

    push ax
    push bx
    push dx

    mov ax,[slY1]
    mov [slY],ax

slantRow:

    mov ax,[slY]
    sub ax,[slY1]
    mov bx,[slX0]
    sub bx,[slX1]
    imul bx
    mov bx,[slY0]
    sub bx,[slY1]
    idiv bx
    add ax,[slX1]
    mov [x],ax

    mov ax,[slY]
    mov [y],ax
    mov ax,[slW]
    mov [w],ax
    mov word [h],1
    call drawRect

    inc word [slY]
    mov ax,[slY]
    cmp ax,[slY0]
    jbe slantRow

    pop dx
    pop bx
    pop ax

    ret


; ==========================================
; PRINT TEXT ROUTINE
; DH = row, DL = column, SI = text, [textColor]
; ==========================================

printText:

    push ax
    push bx
    push dx
    push si

    mov ah,02h
    mov bh,0
    int 10h

printLoop:

    lodsb

    cmp al,0
    je printDone

    mov ah,0Eh
    mov bh,0
    mov bl,[textColor]

    int 10h

    jmp printLoop

printDone:

    pop si
    pop dx
    pop bx
    pop ax

    ret


; ==========================================
; WAIT FOR NEXT TIMER TICK (about 18 per second)
; ==========================================

waitTick:

    push ax
    push cx
    push dx

waitTickLoop:

    xor ah,ah
    int 1Ah
    cmp dx,[lastTick]
    je waitTickLoop
    mov [lastTick],dx

    pop dx
    pop cx
    pop ax
    ret


; ==========================================
; KEYBOARD - drains the BIOS key buffer
; ==========================================

processKeys:

keyLoop:

    mov ah,01h
    int 16h
    jnz keyGot                  ; a key is waiting
    jmp keysDone                ; none -> leave

keyGot:

    xor ah,ah
    int 16h                     ; AH = scan code

    cmp ah,48h                  ; Up
    je keyUp
    cmp ah,39h                  ; Space
    je keySpace
    cmp ah,4Bh                  ; Left
    je keyLeft
    cmp ah,4Dh                  ; Right
    je keyRight
    cmp ah,50h                  ; Down
    je keyDown
    cmp ah,01h                  ; Esc
    je keyEsc
    jmp keyLoop

keyUp:

    mov byte [gear],0
    mov byte [braking],0
    mov ax,[speed]
    add ax,ACCEL
    cmp ax,MAXSPEED
    jbe keyUpSet
    mov ax,MAXSPEED

keyUpSet:

    mov [speed],ax
    jmp keyLoop

keySpace:

    mov byte [braking],1
    jmp keyLoop

keyLeft:

    cmp byte [lane],0
    je keyLoop
    dec byte [lane]
    mov byte [laneChanged],1
    jmp keyLoop

keyRight:

    cmp byte [lane],2
    jae keyLoop
    inc byte [lane]
    mov byte [laneChanged],1
    jmp keyLoop

keyDown:

    cmp word [speed],0
    jne keyLoop
    mov byte [gear],1
    jmp keyLoop

keyEsc:

    mov byte [quitFlag],1

keysDone:

    ret


; ==========================================
; UPDATE SPEED (gradual braking)
; ==========================================

updateSpeed:

    cmp byte [braking],1
    jne updDone

    mov ax,[speed]
    cmp ax,BRAKE
    ja updSub

    mov word [speed],0
    mov byte [braking],0
    ret

updSub:

    sub ax,BRAKE
    mov [speed],ax

updDone:

    ret


; ==========================================
; HUD - redrawn only when something changed
; ==========================================

checkHud:

    mov ax,[speed]
    cmp ax,[hudSpeed]
    jne hudChanged
    mov al,[lane]
    cmp al,[hudLane]
    jne hudChanged
    mov al,[gear]
    cmp al,[hudGear]
    jne hudChanged
    ret

hudChanged:

    mov ax,[speed]
    mov [hudSpeed],ax
    mov al,[lane]
    mov [hudLane],al
    mov al,[gear]
    mov [hudGear],al
    call drawHud
    ret

drawHud:

    push ax
    push bx
    push dx

    RECT 98,173,60,23,00h

    mov ax,[speed]
    xor dx,dx
    mov bx,100
    div bx
    add al,'0'
    mov [speedText],al

    mov ax,dx
    xor dx,dx
    mov bx,10
    div bx
    add al,'0'
    mov [speedText+1],al
    add dl,'0'
    mov [speedText+2],dl

    mov byte [gearText],'D'
    cmp byte [gear],0
    je hudGearSet
    mov byte [gearText],'R'

hudGearSet:

    TEXT 22,14,0Eh,speedText
    TEXT 23,14,07h,kmhText
    TEXT 22,18,0Bh,gearText

    call drawLaneInd

    pop dx
    pop bx
    pop ax
    ret


; ==========================================
; LANE INDICATOR - 3 boxes, current lane green
; ==========================================

drawLaneInd:

    push ax
    push bx
    push cx

    xor bx,bx

laneIndLoop:

    mov ax,bx
    shl ax,2
    mov cx,ax
    shl ax,2
    add ax,cx
    add ax,24
    mov [x],ax
    mov word [y],186
    mov word [w],16
    mov word [h],8
    mov byte [color],07h
    cmp bl,[lane]
    jne laneIndDraw
    mov byte [color],0Ah

laneIndDraw:

    call drawRect
    inc bx
    cmp bx,3
    jb laneIndLoop

    pop cx
    pop bx
    pop ax
    ret


; ==========================================
; CUSTOM VGA COLOUR PALETTE
; ==========================================

setPalette:

    push ax
    push dx

    SETPAL 09h,35,48,63     ; light blue sky
    SETPAL 02h,20,38,15     ; natural green grass
    SETPAL 08h,23,23,26     ; grey road
    SETPAL 0Ch,63,32,5      ; orange bonnet
    SETPAL 0Dh,63,48,24     ; bonnet highlight
    SETPAL 11h,48,20,2      ; bonnet shade
    SETPAL 13h,13,13,15     ; dashboard
    SETPAL 14h,60,46,34     ; skin
    SETPAL 16h,46,32,22     ; skin (finger lines)
    SETPAL 10h,8,14,34      ; jeans
    SETPAL 15h,16,26,52     ; jeans highlight
    SETPAL 12h,24,30,46     ; shirt sleeve
    SETPAL 17h,50,42,34     ; building beige
    SETPAL 18h,45,20,16     ; building brick
    SETPAL 19h,28,34,44     ; building blue-grey
    SETPAL 1Ah,63,60,35     ; lit window
    SETPAL 1Bh,63,22,0      ; traffic cone orange   (parking level)
    SETPAL 1Ch,12,34,20     ; target bay tint       (parking level)

    pop dx
    pop ax

    ret



; ##########################################################
; ##########################################################
;   PHASE 3 : MENU + PARKING LEVEL
; ##########################################################
; ##########################################################

; ---------- Phase 3 constants ----------
CARW   equ 26               ; player / parked car width  (top view)
CARL   equ 40               ; player / parked car length
PMAX   equ 4                ; top parking speed (pixels per tick)
STEER  equ 4                ; pixels moved sideways per steering key press
NOBS   equ 5                ; obstacles: 3 parked cars + 2 cones

; ---------- Phase 3 text ----------
menuTitle   db 'DR. DRIVING LITE',0
menuSub     db 'CHOOSE A LEVEL',0
menuOpt1    db '1 - HIGHWAY  (LEVEL 1)',0
menuOpt2    db '2 - PARKING  (LEVEL 2)',0
menuHint1   db 'UP=DRIVE DOWN=REVERSE SPACE=BRAKE',0
menuHint2   db 'LEFT/RIGHT=STEER   ESC=BACK/QUIT',0

parkTitle   db 'PARKING, LEVEL 2',0
parkSub     db 'PARK IN BAY P   ESC=MENU',0
sensorText  db 'SENSOR',0
gearPText   db 'GEAR D',0
spdPText    db 'SPEED 0',0
steerHint   db 'L/R: STEER',0
hintUp      db 'UP: DRIVE',0
hintDown    db 'DOWN: REVERSE',0
hintSpace   db 'SPACE: BRAKE',0
tryAgainText db 'TRY AGAIN',0
parkedText  db 'PARKED!',0
parkWinText db 'LEVEL COMPLETE',0

; ---------- Parking state ----------
pcx      dw 0               ; player car top-left x
pcy      dw 0               ; player car top-left y
oldPx    dw 0
oldPy    dw 0
pState   db 0               ; 0 = driving, 1 = crashed, 2 = parked
pTimer   db 0
pNew     db 0               ; 1 = a message must be drawn now
minGap   dw 0               ; distance to the nearest object (pixels)
cR       dw 0
cB       dw 0
sensStep db 1               ; 1 = green, 2 = yellow, 3 = red
hpSpeed  dw 0FFFFh          ; parking HUD cache
hpGear   db 0FFh
hpStep   db 0FFh
litCol   db 0
pcBody   db 0               ; colours for drawCarTop
pcRoof   db 0
pcTail   db 0

; obstacles: left, top, right, bottom (right/bottom are exclusive)
obsL dw 27,75,171,102,162
obsT dw 118,118,118,94,94
obsR dw 53,101,197,112,172
obsB dw 158,158,158,104,104
pkBody db 01h,04h,0Ah       ; colours of the 3 parked cars
pkRoof db 09h,0Ch,02h


; ==========================================
; PHASE 3 MACROS
; ==========================================

; CRECT dx,dy,w,h  - rectangle relative to the car, colour already in [color]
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

; SETCOL colour
%macro SETCOL 1
    mov byte [color],%1
%endmacro

; CONE x,y  - traffic cone seen from above (10x10)
%macro CONE 2
    RECT %1,%2,10,10,1Bh
    RECT %1+2,%2+2,6,6,0Fh
    RECT %1+3,%2+3,4,4,1Bh
%endmacro


; ==========================================
; MENU
; ==========================================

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
    int 16h                     ; AL = ascii, AH = scan code

    cmp al,'1'
    jne menuNot1
    jmp near startHighway

menuNot1:

    cmp al,'2'
    jne menuNot2
    jmp near startParking

menuNot2:

    cmp ah,01h                  ; Esc quits to DOS
    jne menuWait

    mov ax,0003h
    int 10h
    mov ax,4C00h
    int 21h


; ==========================================
; THROW AWAY ANY KEYS WAITING IN THE BUFFER
; ==========================================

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


; ==========================================
; HIGHWAY: reset everything, then start
; ==========================================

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


; ==========================================
; PARKING: start the level
; ==========================================

startParking:

    mov word [drawSeg],0A000h
    RECT 0,0,320,200,00h
    call drawParkStatic         ; banner + dashboard on the screen

    mov word [drawSeg],BGSEG    ; the lot goes into the background buffer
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


; ==========================================
; PARKING: main loop
; ==========================================

parkLoop:

    call waitTick
    cmp byte [pState],0
    je parkPlay
    jmp near parkWaiting

parkPlay:

    mov ax,[pcx]                ; remember where we were (for crash revert)
    mov [oldPx],ax
    mov ax,[pcy]
    mov [oldPy],ax

    call processKeysP
    cmp byte [quitFlag],1
    jne parkGo
    jmp near menu               ; Esc -> back to the menu

parkGo:

    call updateSpeedP
    call moveP
    call calcGap
    cmp word [minGap],0
    jge parkNoHit

    ; ---- touched something: undo the move, stop, crash ----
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


; ---- crashed (state 1) or parked (state 2): wait ----
parkWaiting:

    cmp byte [pState],1
    jne parkEnded

    call flushKeys              ; crashed: show message, then restart
    inc byte [pTimer]
    cmp byte [pTimer],CRASHTIME
    jb parkWaitBack
    call resetParking           ; put the car back at the start

parkWaitBack:

    jmp near parkLoop

parkEnded:                      ; parked: any key -> menu

    cmp byte [pTimer],27        ; first ~1.5 s: ignore keys still pressed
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


; ==========================================
; PARKING: keyboard
; UP    = drive forward (from reverse: slows down, then drive)
; DOWN  = at speed 0 selects reverse; in reverse it accelerates
; SPACE = brake      LEFT/RIGHT = steer (only while moving)
; ==========================================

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
    mov byte [gear],0           ; stopped in reverse -> back to drive
    jmp pkAccel

pkUpSlow:

    dec word [speed]            ; moving in reverse: UP slows down
    jmp pkLoop

pkDown:

    cmp byte [gear],1
    je pkAccel2
    cmp word [speed],0          ; reverse can only be selected at speed 0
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


; ==========================================
; PARKING: braking + movement
; ==========================================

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
    sub [pcy],ax                ; forward = up the screen
    jmp mpClamp

mpRev:

    add [pcy],ax                ; reverse = down the screen

mpClamp:                        ; keep the car inside the lot walls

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


; ==========================================
; PARKING SENSOR: distance to the nearest object
; For every obstacle: gap = biggest of the horizontal and
; vertical gaps (negative on both = the boxes overlap = touch)
; out: [minGap] (negative = touching something)
; ==========================================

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

    mov ax,[obsL+bx]            ; horizontal gap
    sub ax,[cR]
    mov dx,[pcx]
    sub dx,[obsR+bx]
    cmp ax,dx
    jge cgH
    mov ax,dx

cgH:

    mov cx,[obsT+bx]            ; vertical gap
    sub cx,[cB]
    mov dx,[pcy]
    sub dx,[obsB+bx]
    cmp cx,dx
    jge cgV
    mov cx,dx

cgV:

    cmp ax,cx                   ; bigger of the two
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

; three sensor steps from the gap
computeStep:

    mov ax,[minGap]
    mov byte [sensStep],1       ; green  : far
    cmp ax,24
    jge csDone
    mov byte [sensStep],2       ; yellow : close
    cmp ax,12
    jge csDone
    mov byte [sensStep],3       ; red    : very close

csDone:

    ret

; success: stopped, fully inside the bay (touching nothing - checked before)
checkParked:

    cmp word [speed],0
    jne cpNo
    cmp word [pcx],114          ; bay inside: x 114..159, y 110..165
    jb cpNo
    cmp word [pcx],134          ; 134 + 26 = 160
    ja cpNo
    cmp word [pcy],110
    jb cpNo
    cmp word [pcy],126          ; 126 + 40 = 166
    ja cpNo
    mov byte [pState],2
    mov byte [pTimer],0
    mov byte [pNew],1

cpNo:

    ret


; ==========================================
; PARKING: drawing the frame
; the lot (rows 24-167) is copied from the background buffer,
; the player car is drawn on top, then it all goes to the screen
; ==========================================

; AX = source segment, BX = destination segment
copyLot:

    push ds
    push es
    mov ds,ax
    mov es,bx
    mov si,7680                 ; row 24 * 320
    mov di,7680
    mov cx,23040                ; 144 rows * 320 / 2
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

    mov byte [pcBody],0Ch       ; orange, like the bonnet
    mov byte [pcRoof],0Dh
    mov byte [pcTail],04h       ; red tail lights
    cmp byte [gear],1
    jne dpDraw
    mov byte [pcTail],0Fh       ; white reverse lights

dpDraw:

    call drawCarTop
    ret

; car seen from above, nose up. top-left = [pcx],[pcy]
; colours: [pcBody] [pcRoof] [pcTail]
drawCarTop:

    push ax

    mov al,[pcBody]             ; body
    mov [color],al
    CRECT 0,0,CARW,CARL

    SETCOL 00h                  ; wheels
    CRECT -3,6,3,10
    CRECT CARW,6,3,10
    CRECT -3,26,3,10
    CRECT CARW,26,3,10

    SETCOL 0Bh                  ; windscreen and rear window
    CRECT 3,8,20,8
    CRECT 3,29,20,6

    mov al,[pcRoof]             ; roof
    mov [color],al
    CRECT 3,17,20,11

    SETCOL 0Eh                  ; headlights
    CRECT 1,1,6,3
    CRECT 19,1,6,3

    mov al,[pcTail]             ; tail / reverse lights
    mov [color],al
    CRECT 1,36,6,3
    CRECT 19,36,6,3

    pop ax
    ret


; ==========================================
; PARKING: the lot (drawn once into the background buffer)
; ==========================================

drawLot:

    RECT 0,24,320,144,08h               ; asphalt
    RECT 0,24,320,2,07h                 ; walls
    RECT 0,166,320,2,07h
    RECT 0,24,2,144,07h
    RECT 318,24,2,144,07h

    mov bx,24                           ; dashed line along the aisle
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

    RECT 114,110,46,56,1Ch              ; target bay floor
    RECT 16,108,2,58,0Fh                ; bay dividers
    RECT 64,108,2,58,0Fh
    RECT 112,108,2,58,0Ah               ; target bay sides in green
    RECT 160,108,2,58,0Ah
    RECT 208,108,2,58,0Fh
    RECT 256,108,2,58,0Fh
    RECT 304,108,2,58,0Fh
    RECT 114,108,46,2,0Ah               ; target bay entrance line

    RECT 128,128,4,22,0Fh               ; the letter P
    RECT 128,128,14,4,0Fh
    RECT 128,138,14,4,0Fh
    RECT 138,128,4,14,0Fh

    xor si,si                           ; the 3 parked cars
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

    CONE 102,94                         ; 2 cones at the bay entrance
    CONE 162,94
    ret


; ==========================================
; PARKING: banner + dashboard (drawn once on the screen)
; ==========================================

drawParkStatic:

    RECT 0,0,320,24,13h                 ; banner
    RECT 0,23,320,1,0Ch
    TEXT 1,12,0Eh,parkTitle
    TEXT 2,8,07h,parkSub

    RECT 0,168,320,32,13h               ; dashboard
    RECT 0,168,320,1,08h
    TEXT 21,13,0Fh,sensorText
    RECT 100,178,112,18,07h
    RECT 102,180,108,14,00h
    TEXT 22,27,0Ah,hintUp
    TEXT 23,27,0Eh,hintDown
    TEXT 24,27,0Bh,hintSpace
    ret

; gear + speed text (only when they change)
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

; sensor bar: 3 blocks, 1 = green, 2 = yellow, 3 = red
drawParkSensor:

    push si

    mov al,[sensStep]
    cmp al,[hpStep]
    jne dpsDo
    pop si
    ret

dpsDo:

    mov [hpStep],al
    mov al,0Ah                  ; green
    cmp byte [sensStep],2
    jb dpsCol
    mov al,0Eh                  ; yellow
    je dpsCol
    mov al,04h                  ; red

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
    mov al,08h                  ; block not lit
dpsDraw:
    mov [color],al
    call drawRect

    inc si
    cmp si,3
    jb dpsLoop

    pop si
    ret


; ==========================================
; PARKING: message box (crash / parked)
; ==========================================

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
