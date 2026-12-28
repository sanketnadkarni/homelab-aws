# Template rendered once by wg-setup.sh. Placeholders are replaced on the host,
# so the server private key never passes through Terraform or its state.
[Interface]
Address = 10.8.0.1/24
ListenPort = 51820
PrivateKey = __SERVER_PRIVATE_KEY__

# Full-tunnel clients: forward their traffic and NAT it out of the instance NIC.
PostUp = iptables -A FORWARD -i %i -j ACCEPT; iptables -A FORWARD -o %i -j ACCEPT; iptables -t nat -A POSTROUTING -s 10.8.0.0/24 -o __WAN_IFACE__ -j MASQUERADE
PostDown = iptables -D FORWARD -i %i -j ACCEPT; iptables -D FORWARD -o %i -j ACCEPT; iptables -t nat -D POSTROUTING -s 10.8.0.0/24 -o __WAN_IFACE__ -j MASQUERADE

# Peers are appended below by wg-add-client.
