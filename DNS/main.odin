package main

import "core:bytes"
import "core:fmt"
import "core:net"
import "core:os"
import "core:strings"
import "core:time"

DNS_Header :: struct #packed {
	id:      u16be,
	flags:   u16be,
	qdcount: u16be,
	ancount: u16be,
	nscount: u16be,
	arcount: u16be,
}

main :: proc() {

	ep4, _, resolve_err := net.resolve("8.8.8.8:53")
	if resolve_err != nil {
		fmt.eprintfln("failed to resolve endpoint: %v", resolve_err)
		os.exit(1)
	}

	udp_family := net.family_from_endpoint(ep4)
	sock, err := net.make_unbound_udp_socket(udp_family)
	if err != nil {
		fmt.eprintfln("failed to create socket: %v", err)
		os.exit(1)
	}
	defer net.close(sock)

	net.set_option(sock, .Receive_Timeout, time.Second * 5)

	header := DNS_Header {
		id      = 0x1234,
		flags   = 0x0100,
		qdcount = 1,
		ancount = 0,
		nscount = 0,
		arcount = 0,
	}

	buf: bytes.Buffer
	bytes.buffer_init_allocator(&buf, 0, 1024)
	defer bytes.buffer_destroy(&buf)

	header_slice := (cast([^]u8)&header)[:size_of(DNS_Header)]
	bytes.buffer_write(&buf, header_slice)

	domain := "google.com"
	for token in strings.split_iterator(&domain, ".") {
		if len(token) > 63 {
			fmt.eprintln("label too long")
			return
		}

		bytes.buffer_write_byte(&buf, u8(len(token)))
		bytes.buffer_write_string(&buf, token)
	}

	bytes.buffer_write_byte(&buf, 0)

	query_data := [2]u16be{1, 1}
	query_slice := (cast([^]u8)&query_data)[:size_of(query_data)]
	bytes.buffer_write(&buf, query_slice)

	query_payload := bytes.buffer_to_bytes(&buf)

	_, send_err := net.send(sock, query_payload, ep4)
	if send_err != nil {
		fmt.eprintfln("failed to send query: %v", send_err)
		return
	}

	fmt.printfln("sent dns query (%d bytes) successfully.", len(query_payload))

	recv_buf: [512]u8
	n_bytes, remote_op, recv_err := net.recv_udp(sock, recv_buf[:])
	if recv_err != nil {
		fmt.eprintfln("failed to receive response: %v", recv_err)
		return
	}

	fmt.printfln("received response (%d bytes) from %v", n_bytes, remote_op)
}
