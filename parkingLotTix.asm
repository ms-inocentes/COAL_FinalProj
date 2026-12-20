; Parking Lot Ticketing and Fee Calculator for emu8086
#make_COM#
org 100h
; Skip the data tables when the COM program starts.
jmp start

show macro message
    lea dx, message
    mov ah, 09h
    int 21h
endm

    max_slots equ 10

    ; Each slot uses the same index across all arrays. Ticket 0 means vacant.
    ticket_ids dw 10 dup(0)
    plate_strs db 130 dup('$')
    veh_type db 10 dup(0)
    entry_hour db 10 dup(0)
    hourly_rates dw 30, 50, 80

    occupied_slots db 0
    total_served dw 0
    count_moto dw 0
    count_sedan dw 0
    count_suv dw 0
    total_revenue dw 0

    temp_ticket dw 0
    temp_type db 0
    temp_hour db 0
    slot_idx dw 0

    menu_hdr db 13, 10, 13, 10, '=== 8086 PARKING TICKETING & FEE SYSTEM ===$'
    menu_1 db 13, 10, '[1] Log Vehicle Entry (Issue Ticket)$'
    menu_2 db 13, 10, '[2] Process Vehicle Exit & Fee Checkout$'
    menu_3 db 13, 10, '[3] View Live Parking Slot Map$'
    menu_4 db 13, 10, '[4] Search Parked Vehicle by Ticket ID$'
    menu_5 db 13, 10, '[5] View Daily Parking Summary$'
    menu_6 db 13, 10, '[6] Exit Program$'
    prompt_choice db 13, 10, 'Enter Choice: $'

    prompt_ticketID db 13, 10, 'Enter Ticket ID (1001-9999): $'
    prompt_plateNum db 13, 10, 'Enter Plate Number (Max 12 chars): $'
    prompt_type db 13, 10, 'Select Vehicle Type [1-Moto, 2-Sedan, 3-SUV]: $'
    prompt_hour db 13, 10, 'Enter Entry Hour (0-23): $'

    msg_ok_1 db 13, 10, '[OK] Ticket $'
    msg_ok_2 db ' issued. Assigned to Slot $'
    msg_dot db '.$'

    err_full db 13, 10, '[ERROR] Parking lot is full (10/10 slots occupied).$'
    err_choice db 13, 10, '[ERROR] Invalid menu choice!$'
    err_ticketID db 13, 10, '[ERROR] Ticket ID must be 1001-9999!$'
    err_duplicate db 13, 10, '[ERROR] Duplicate active Ticket ID!$'
    err_type db 13, 10, '[ERROR] Invalid type! Enter 1, 2, or 3.$'
    err_hour db 13, 10, '[ERROR] Invalid hour! Enter 0-23.$'
    revenue_high dw 0
    type_names dw offset moto, offset sedan, offset suv
    moto db 'Motorcycle$'
    sedan db 'Sedan$'
    suv db 'SUV/Van$'
    input_buf db 32,0,32 dup(0)
    bad_plate db 13,10,'[ERROR] Use 1-12 printable characters, excluding dollar signs.$'
    missing db 13,10,'[ERROR] Active ticket not found.$'
    slot_label db 13,10,'Slot $'
    empty_label db ' [VACANT]$'
    active_label db ' [OCCUPIED] ID $'
    plate_label db '  Plate $'
    time_label db '  Entry $'
    minutes db ':00$'
    gap db '  $'
    exit_prompt db 13,10,'Enter Exit Hour (0-23): $'
    receipt_hdr db 13,10,'=== PARKING CHECKOUT RECEIPT ===$'
    duration db 13,10,'Hours parked: $'
    rate_label db '  Rate per hour: $'
    base_label db 13,10,'Base fee: $'
    extra_label db '  Surcharge: $'
    total_label db 13,10,'Total payable (PHP): $'
    released db 13,10,'[OK] Slot vacated and revenue updated.$'
    report db 13,10,'=== DAILY SUMMARY ===',13,10,'Occupied: $'
    served db '/10  Vehicles served: $'
    bikes db 13,10,'Motorcycles: $'
    cars db '  Sedans: $'
    vans db '  SUVs/Vans: $'
    revenue db 13,10,'Revenue collected (PHP): $'
    bye db 13,10,'Parking system closed.',13,10,'$'
    hours dw 0
    extra_fee dw 0
    fee dw 0

start:
    push cs
    pop ds
    mov ax, 3
    int 10h
; Return here after each operation until the user selects 6.
main_menu:
    show menu_hdr
    show menu_1
    show menu_2
    show menu_3
    show menu_4
    show menu_5
    show menu_6
    show prompt_choice
    call read_number
    jc invalid_choice
    cmp ax,1
    je issue
    cmp ax,2
    je checkout
    cmp ax,3
    je map_view
    cmp ax,4
    je search
    cmp ax,5
    je summary
    cmp ax,6
    je quit
invalid_choice:
    show err_choice
    jmp main_menu
issue:
    call log_entry
    jmp main_menu
checkout:
    call process_exit
    jmp main_menu
map_view:
    xor si,si
next_slot:
    call display_slot
    inc si
    cmp si,max_slots
    jb next_slot
    jmp main_menu
search:
    call lookup
    jmp main_menu
summary:
    call daily_report
    jmp main_menu
quit:
    show bye
    mov ax,4c00h
    int 21h

; DOS reads a full line. Byte 1 holds its length and text starts at byte 2.
read_line proc
    mov input_buf[1],0
    lea dx,input_buf
    mov ah,0ah
    int 21h
    ret
read_line endp

; Return up to four decimal digits in AX. Set carry for invalid input.
read_number proc
    push si
    call read_line
    xor cx,cx
    mov cl,input_buf[1]
    jcxz number_bad
    cmp cx,4
    ja number_bad
    lea si,input_buf[2]
    xor ax,ax
    mov bx,10
digit_loop:
    mul bx
    mov dl,[si]
    sub dl,'0'
    cmp dl,9
    ja number_bad
    xor dh,dh
    add ax,dx
    inc si
    loop digit_loop
    clc
    pop si
    ret
number_bad:
    stc
    pop si
    ret
read_number endp

read_ticket proc
ask_id:
    show prompt_ticketID
    call read_number
    jc id_bad
    cmp ax,1001
    jae id_ok
id_bad:
    show err_ticketID
    jmp ask_id
id_ok:
    mov temp_ticket,ax
    ret
read_ticket endp

; DX points to the prompt. Retry until AX is between 0 and 23.
read_hour proc
ask_hour:
    push dx
    mov ah,09h
    int 21h
    call read_number
    pop dx
    jc hour_bad
    cmp ax,23
    jbe hour_ok
hour_bad:
    push dx
    show err_hour
    pop dx
    jmp ask_hour
hour_ok:
    ret
read_hour endp

; Search for AX. SI is the slot index and DI = 2 * SI for word tickets.
find_ticket proc
    xor si,si
    xor di,di
scan_slot:
    ; A match clears carry. Scanning all ten slots without a match sets it.
    cmp ticket_ids[di],ax
    je found
    inc si
    add di,2
    cmp si,max_slots
    jb scan_slot
    stc
    ret
found:
    clc
    ret
find_ticket endp

; DI = 13 * SI for 12 plate characters and a dollar terminator.
plate_offset proc
    mov ax,13
    mul si
    mov di,ax
    ret
plate_offset endp

; Find the first vacancy, then reject any duplicate active ID.
log_entry proc
    cmp occupied_slots,max_slots
    jae lot_full
    xor ax,ax
    call find_ticket
    jnc available
lot_full:
    show err_full
    ret
available:
    mov slot_idx,si
new_id:
    call read_ticket
    call find_ticket
    jc ask_plate
    show err_duplicate
    jmp new_id
plate_error:
    show bad_plate
ask_plate:
    show prompt_plateNum
    call read_line
    xor cx,cx
    mov cl,input_buf[1]
    jcxz plate_error
    cmp cx,12
    ja plate_error
    mov si,slot_idx
    call plate_offset
    xor bx,bx
    xor dl,dl
copy_plate:
    mov al,input_buf[bx+2]
    cmp al,' '
    jb plate_error
    cmp al,126
    ja plate_error
    cmp al,'$'
    je plate_error
    cmp al,' '
    je store_char
    mov dl,1
store_char:
    mov plate_strs[di],al
    inc di
    inc bx
    loop copy_plate
    or dl,dl
    jz plate_error
    mov plate_strs[di],'$'
ask_type:
    show prompt_type
    call read_number
    jc type_bad
    cmp ax,1
    jb type_bad
    cmp ax,3
    jbe type_ok
type_bad:
    show err_type
    jmp ask_type
type_ok:
    mov temp_type,al
    lea dx,prompt_hour
    call read_hour
    mov si,slot_idx
    mov entry_hour[si],al
    mov al,temp_type
    mov veh_type[si],al
    mov di,si
    shl di,1
    mov ax,temp_ticket
    mov ticket_ids[di],ax
    inc occupied_slots
    inc total_served
    call type_offset
    ; BX selects one of the three consecutive category counters.
    inc count_moto[bx]
    show msg_ok_1
    mov ax,temp_ticket
    call print_uint16
    show msg_ok_2
    mov ax,si
    inc ax
    call print_uint16
    show msg_dot
    ret
log_entry endp

; BX = 2 * (type - 1) for word tables of rates, names and counts.
type_offset proc
    xor bx,bx
    mov bl,veh_type[si]
    dec bx
    shl bx,1
    ret
type_offset endp

; Show the active ticket or return with carry set if missing.
lookup proc
    call read_ticket
    call find_ticket
    jnc matched
    show missing
    stc
    ret
matched:
    call display_slot
    clc
    ret
lookup endp

; Show slot SI + 1. Skip old vehicle details when the slot is vacant.
display_slot proc
    show slot_label
    mov ax,si
    inc ax
    call print_uint16
    mov di,si
    shl di,1
    cmp ticket_ids[di],0
    jne occupied
    show empty_label
    ret
occupied:
    show active_label
    mov ax,ticket_ids[di]
    call print_uint16
    show plate_label
    call plate_offset
    lea dx,plate_strs[di]
    mov ah,09h
    int 21h
    show gap
    call type_offset
    mov dx,type_names[bx]
    mov ah,09h
    int 21h
    show time_label
    cmp entry_hour[si],10
    jae two_digits
    mov dl,'0'
    mov ah,02h
    int 21h
two_digits:
    xor ax,ax
    mov al,entry_hour[si]
    call print_uint16
    show minutes
    ret
display_slot endp

process_exit proc
    call lookup
    jnc bill
    ret
bill:
    lea dx,exit_prompt
    call read_hour
    xor bx,bx
    mov bl,entry_hour[si]
    mov extra_fee,0
    ; Subtract entry hour BX from exit hour AX. Borrow means an overnight stay.
    sub ax,bx
    jnc same_day
    add ax,24
    jmp surcharge
; Charge at least one hour when entry and exit times match.
same_day:
    or ax,ax
    jnz check_length
    inc ax
check_length:
    cmp ax,8
    jbe price
; Add 150 once for overnight stays or stays longer than eight hours.
surcharge:
    mov extra_fee,150
price:
    mov hours,ax
    call type_offset
    mul hourly_rates[bx]
    mov fee,ax
    show receipt_hdr
    ; Print the vehicle details with the bill before releasing the slot.
    call display_slot
    call type_offset
    show duration
    mov ax,hours
    call print_uint16
    show rate_label
    mov ax,hourly_rates[bx]
    call print_uint16
    show base_label
    mov ax,fee
    call print_uint16
    show extra_label
    mov ax,extra_fee
    call print_uint16
    show total_label
    mov ax,fee
    add ax,extra_fee
    call print_uint16
    add total_revenue,ax
    ; Carry any overflow into the upper word of daily revenue.
    adc revenue_high,0
    mov di,si
    shl di,1
    mov ticket_ids[di],0
    mov veh_type[si],0
    mov entry_hour[si],0
    ; Clear only this slot's 12 plate characters and terminator.
    call plate_offset
    mov cx,13
clear_plate:
    mov plate_strs[di],'$'
    inc di
    loop clear_plate
    dec occupied_slots
    show released
    ret
process_exit endp

; Counts include all entries this session. Revenue includes completed exits.
daily_report proc
    show report
    xor ax,ax
    mov al,occupied_slots
    call print_uint16
    show served
    mov ax,total_served
    call print_uint16
    show bikes
    mov ax,count_moto
    call print_uint16
    show cars
    mov ax,count_sedan
    call print_uint16
    show vans
    mov ax,count_suv
    call print_uint16
    show revenue
    mov ax,total_revenue
    mov dx,revenue_high
    call print_long
    ret
daily_report endp

print_uint16 proc
    xor dx,dx
    call print_long
    ret
print_uint16 endp

; Divide DX:AX by ten and stack the remainders to print digits in order.
print_long proc
    push ax
    push bx
    push cx
    push si
    xor cx,cx
    mov bx,10
divide_next:
    mov si,ax
    mov ax,dx
    xor dx,dx
    div bx
    xchg ax,si
    div bx
    push dx
    inc cx
    mov dx,si
    or si,ax
    jnz divide_next
emit_digit:
    pop dx
    add dl,'0'
    mov ah,02h
    int 21h
    loop emit_digit
    pop si
    pop cx
    pop bx
    pop ax
    ret
print_long endp
end
