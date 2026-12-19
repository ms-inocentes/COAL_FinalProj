TITLE Parking Lot Ticketing and Fee Calculator
.model small
.stack 0100h

.data
    max_slots equ 10

    ; Parallel arrays for slots 1-10
    ticket_ids dw 10 dup(0) ; 0 means vacant
    plate_strs db 120 dup('$') ; 10 slots x 12 bytes
    veh_type db 10 dup(0) ; 1=Moto, 2=Sedan, 3=SUV
    entry_hour db 10 dup(0) ; 0-23 format
    hourly_rates dw 30, 50, 80

    ; Counters
    occupied_slots db 0
    total_served db 0
    count_moto db 0
    count_sedan db 0
    count_suv db 0
    total_revenue dw 0

    ; Temp Variables
    temp_ticket dw 0
    temp_type db 0
    temp_hour db 0
    slot_idx dw 0

    ; Menu and Messages
    menu_hdr db 10, 13, 10, 13, '=== 8086 PARKING TICKETING & FEE SYSTEM ===$'
    menu_1 db 10, 13, '[1] Log Vehicle Entry (Issue Ticket)$'
    menu_2 db 10, 13, '[2] Process Vehicle Exit & Fee Checkout$'
    menu_3 db 10, 13, '[3] View Live Parking Slot Map$'
    menu_4 db 10, 13, '[4] Search Parked Vehicle by Ticket ID$'
    menu_5 db 10, 13, '[5] View Daily Parking Summary$'
    menu_6 db 10, 13, '[6] Exit Program$'
    prompt_choice db 10, 13, 'Enter Choice: $'

    prompt_ticketID db 10, 13, 'Enter Ticket ID (1001-9999): $'
    prompt_plateNum db 10, 13, 'Enter Plate Number (Max 11 chars): $'
    prompt_type db 10, 13, 'Select Vehicle Type [1-Moto, 2-Sedan, 3-SUV]: $'
    prompt_hour db 10, 13, 'Enter Entry Hour (0-23): $'

    msg_ok_1 db 10, 13, '[OK] Ticket $'
    msg_ok_2 db ' issued. Assigned to Slot $'
    msg_dot db '.$'

    err_full db 10, 13, '[ERROR] Parking lot is full (10/10 slots occupied).$'
    err_choice db 10, 13, '[ERROR] Invalid menu choice!$'
    err_ticketID db 10, 13, '[ERROR] Ticket ID must be 1001-9999!$'
    err_duplicate db 10, 13, '[ERROR] Duplicate active Ticket ID!$'
    err_type db 10, 13, '[ERROR] Invalid type! Enter 1, 2, or 3.$'
    err_hour db 10, 13, '[ERROR] Invalid hour! Enter 0-23.$'
    msg_stub db 10, 13, '[INFO] Feature coming in next step.$'

.code
    mov ax, 03h
    int 10h

    mov ax, @data
    mov ds, ax

main_menu:
    lea dx, menu_hdr
    mov ah, 09
    int 21h
    
    lea dx, menu_1
    mov ah, 09
    int 21h
    
    lea dx, menu_2
    mov ah, 09
    int 21h
    
    lea dx, menu_3
    mov ah, 09
    int 21h
    
    lea dx, menu_4
    mov ah, 09
    int 21h
    
    lea dx, menu_5
    mov ah, 09
    int 21h
    
    lea dx, menu_6
    mov ah, 09
    int 21h
    
    lea dx, prompt_choice
    mov ah, 09
    int 21h

    mov ah, 01
    int 21h

    cmp al, '1'
    je do_entry
    cmp al, '2'
    je do_stub
    cmp al, '3'
    je do_stub
    cmp al, '4'
    je do_stub
    cmp al, '5'
    je do_stub
    cmp al, '6'
    je exit_prog

    lea dx, err_choice
    mov ah, 09
    int 21h
    jmp main_menu

do_stub:
    lea dx, msg_stub
    mov ah, 09
    int 21h
    jmp main_menu

do_entry:
    call log_vehicle_entry
    jmp main_menu

exit_prog:
    mov ah, 4ch
    int 21h

log_vehicle_entry proc
    ; Check if full
    cmp occupied_slots, max_slots
    jb find_empty_slot

    lea dx, err_full
    mov ah, 09
    int 21h
    ret

find_empty_slot:
    mov si, 0 ; Byte offset
    mov cx, 0 ; Slot index
scan_loop:
    cmp ticket_ids[si], 0
    je slot_found
    add si, 2
    inc cx
    cmp cx, max_slots
    jb scan_loop

    lea dx, err_full
    mov ah, 09
    int 21h
    ret

slot_found:
    mov slot_idx, cx

get_ticket:
    lea dx, prompt_ticketID
    mov ah, 09
    int 21h

    call read_uint16
    jc bad_ticket

    cmp ax, 1001
    jb bad_ticket
    cmp ax, 9999
    ja bad_ticket

    mov temp_ticket, ax

    ; Check duplicate ticket ID
    mov si, 0
    mov cx, max_slots
duplicate_check:
    cmp ticket_ids[si], ax
    je duplicate_ticket
    add si, 2
    loop duplicate_check
    jmp get_plate

bad_ticket:
    lea dx, err_ticketID
    mov ah, 09
    int 21h
    jmp get_ticket

duplicate_ticket:
    lea dx, err_duplicate
    mov ah, 09
    int 21h
    jmp get_ticket

get_plate:
    lea dx, prompt_plateNum
    mov ah, 09
    int 21h

    ; Offset = slot_idx * 12
    mov ax, slot_idx
    mov bx, 12
    mul bx
    mov di, ax

    ; Clear old plate with '$'
    push di
    mov cx, 12
clear_buffer:
    mov plate_strs[di], '$'
    inc di
    loop clear_buffer
    pop di

    mov cx, 0 ; Character count
read_plate_loop:
    mov ah, 01
    int 21h
    cmp al, 13 ; Enter key
    je get_type
    cmp cx, 11
    jae read_plate_loop

    mov plate_strs[di], al
    inc di
    inc cx
    jmp read_plate_loop

get_type:
    lea dx, prompt_type
    mov ah, 09
    int 21h

    mov ah, 01
    int 21h
    cmp al, '1'
    jb bad_type
    cmp al, '3'
    ja bad_type

    sub al, 48
    mov temp_type, al
    jmp get_hour

bad_type:
    lea dx, err_type
    mov ah, 09
    int 21h
    jmp get_type

get_hour:
    lea dx, prompt_hour
    mov ah, 09
    int 21h

    call read_uint16
    jc bad_hour
    cmp ax, 23
    ja bad_hour

    mov temp_hour, al
    jmp save_record

bad_hour:
    lea dx, err_hour
    mov ah, 09
    int 21h
    jmp get_hour

save_record:
    mov si, slot_idx
    mov al, temp_type
    mov veh_type[si], al
    mov al, temp_hour
    mov entry_hour[si], al

    shl si, 1 ; Multiply by 2 for word array
    mov ax, temp_ticket
    mov ticket_ids[si], ax

    inc occupied_slots
    inc total_served

    cmp temp_type, 1
    je inc_moto
    cmp temp_type, 2
    je inc_sedan
    inc count_suv
    jmp show_ok
inc_moto:
    inc count_moto
    jmp show_ok
inc_sedan:
    inc count_sedan

show_ok:
    lea dx, msg_ok_1
    mov ah, 09
    int 21h

    mov ax, temp_ticket
    call print_uint16

    lea dx, msg_ok_2
    mov ah, 09
    int 21h

    mov ax, slot_idx
    inc ax ; Convert to 1-10
    call print_uint16

    lea dx, msg_dot
    mov ah, 09
    int 21h
    ret
log_vehicle_entry endp

; Reads number into AX, sets CF=1 on error
read_uint16 proc
    push bx
    push cx
    push dx

    mov bx, 0
    mov cx, 0

ru_loop:
    mov ah, 01
    int 21h

    cmp al, 13
    je ru_enter

    cmp al, '0'
    jb ru_err
    cmp al, '9'
    ja ru_err

    sub al, 48
    mov ah, 0
    push ax

    mov ax, bx
    mov dx, 10
    mul dx
    mov bx, ax
    pop ax
    add bx, ax

    inc cx
    jmp ru_loop

ru_enter:
    cmp cx, 0
    je ru_err
    mov ax, bx
    clc
    jmp ru_done

ru_err:
    stc

ru_done:
    pop dx
    pop cx
    pop bx
    ret
read_uint16 endp

; Prints 16-bit number in AX
print_uint16 proc
    push ax
    push bx
    push cx
    push dx

    mov cx, 0
    mov bx, 10

pu_div:
    mov dx, 0
    div bx
    push dx
    inc cx
    cmp ax, 0
    jne pu_div

pu_print:
    pop dx
    add dl, 48
    mov ah, 02
    int 21h
    loop pu_print

    pop dx
    pop cx
    pop bx
    pop ax
    ret
print_uint16 endp

end
