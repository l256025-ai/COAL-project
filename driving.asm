[org 0x0100]

jmp start

x dw 0
y dw 0
w dw 0
h dw 0
color db 0
rowCount dw 0

roadY dw 0
roadHalf dw 0

bonnetY dw 0
bonnetHalf dw 0

wheelIndex dw 0
wheelWidth dw 0

distanceText db 'DIST 420 / 1000 m',0
scoreText db 'SCORE 475',0
speedText db '078',0
fuelText db 'FUEL',0

outerWheel db 8,14,19,23,27,30,32,34,35,35,35,35,35,35,35,35,35,34,32,30,27,23,19,14,8

innerWheel db 4,10,14,18,21,24,26,27,28,28,28,28,28,28,28,28,28,27,26,24,21,18,14,10,4

%macro RECT 5
    mov word [x],%1
    mov word [y],%2
    mov word [w],%3
    mov word [h],%4
    mov byte [color],%5
    call drawRect
%endmacro

start:

    mov ax,0013h
    int 10h

    mov ax,0A000h
    mov es,ax

    call setPalette

    RECT 0,0,320,88,09h

    RECT 0,88,320,90,02h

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

    inc word [roadY]
    add word [roadHalf],2

    cmp word [roadHalf],145
    jbe roadContinue

    mov word [roadHalf],145

roadContinue:

    cmp word [roadY],171
    jb roadLoop

    RECT 141,88,2,3,07h
    RECT 177,88,2,3,07h

    RECT 15,168,3,3,07h
    RECT 302,168,3,3,07h

    RECT 153,108,3,7,0Fh
    RECT 145,124,3,8,0Fh
    RECT 135,142,4,9,0Fh
    RECT 125,160,5,10,0Fh

    RECT 167,108,3,7,0Fh
    RECT 175,124,3,8,0Fh
    RECT 185,142,4,9,0Fh
    RECT 195,160,5,10,0Fh

    RECT 128,111,23,19,01h
    RECT 132,105,15,8,09h
    RECT 134,107,5,5,0Bh
    RECT 141,107,4,5,0Bh
    RECT 126,124,4,7,00h
    RECT 149,124,4,7,00h

    RECT 179,116,22,18,03h
    RECT 183,110,14,8,0Ah
    RECT 185,112,5,5,0Bh
    RECT 192,112,4,5,0Bh
    RECT 177,128,4,7,00h
    RECT 199,128,4,7,00h

    mov word [bonnetY],150
    mov word [bonnetHalf],42

bonnetLoop:

    mov ax,160
    sub ax,[bonnetHalf]
    mov [x],ax

    mov ax,[bonnetHalf]
    shl ax,1
    mov [w],ax

    mov ax,[bonnetY]
    mov [y],ax

    mov word [h],1
    mov byte [color],0Ch

    call drawRect

    inc word [bonnetY]
    add word [bonnetHalf],4

    cmp word [bonnetY],178
    jb bonnetLoop

    RECT 0,178,320,22,00h
    RECT 0,178,320,2,08h

    RECT 7,43,9,104,07h
    RECT 9,45,5,100,00h
    RECT 9,91,5,52,04h

    RECT 94,181,67,17,07h
    RECT 97,183,61,13,00h

    RECT 174,181,72,17,07h
    RECT 177,188,66,7,00h
    RECT 179,190,32,3,02h

    RECT 291,154,29,3,00h
    RECT 281,157,39,3,00h
    RECT 275,160,45,5,00h
    RECT 272,165,48,8,00h
    RECT 273,173,47,8,00h
    RECT 278,181,42,7,00h
    RECT 286,188,34,5,00h

    RECT 295,159,25,3,08h
    RECT 287,162,33,5,08h
    RECT 282,167,38,8,08h
    RECT 283,175,37,5,08h

    RECT 300,166,15,16,07h
    RECT 303,169,9,10,08h

    mov dh,1
    mov dl,3
    mov si,distanceText
    call printText

    mov dh,2
    mov dl,3
    mov si,scoreText
    call printText

    mov dh,23
    mov dl,13
    mov si,speedText
    call printText

    mov dh,23
    mov dl,23
    mov si,fuelText
    call printText

    xor ah,ah
    int 16h

    mov ax,0003h
    int 10h

    mov ax,4C00h
    int 21h

drawRect:

    push ax
    push bx
    push cx
    push dx
    push si
    push di
    push es

    mov ax,0A000h
    mov es,ax

    cld

    mov ax,[x]
    add ax,[w]

    cmp ax,320
    jbe widthOK

    mov ax,320
    sub ax,[x]
    mov [w],ax

widthOK:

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

    pop es
    pop di
    pop si
    pop dx
    pop cx
    pop bx
    pop ax

    ret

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
    mov bl,0Fh

    int 10h

    jmp printLoop

printDone:

    pop si
    pop dx
    pop bx
    pop ax

    ret

setPalette:

    push ax
    push dx

    mov dx,03C8h
    mov al,09h
    out dx,al

    inc dx

    mov al,35
    out dx,al

    mov al,48
    out dx,al

    mov al,63
    out dx,al

    mov dx,03C8h
    mov al,02h
    out dx,al

    inc dx

    mov al,20
    out dx,al

    mov al,38
    out dx,al

    mov al,15
    out dx,al

    mov dx,03C8h
    mov al,08h
    out dx,al

    inc dx

    mov al,23
    out dx,al

    mov al,23
    out dx,al

    mov al,26
    out dx,al

    mov dx,03C8h
    mov al,0Ch
    out dx,al

    inc dx

    mov al,63
    out dx,al

    mov al,32
    out dx,al

    mov al,5
    out dx,al

    pop dx
    pop ax

    ret