#!/usr/bin/python

import os
import sys

if __name__ == "__main__":
    if (len(sys.argv) != 4):
        print("Usage (k-ary n-tree Fat Tree): " + sys.argv[0] + " <K> <N> <file_prefix>")
        sys.exit(1)

    K = int(sys.argv[1])
    N = int(sys.argv[2])
    table_prefix = sys.argv[3]

    # Create folder if it doesn't exist
    if not os.path.exists(table_prefix):
        os.makedirs(table_prefix)

    ROOT_NUM_ROUTERS = 1 if N == 1 else (K ** (N - 1)) // 2
    ROOT_RADIX = K if N == 1 else 2 * K

    for level in range(N):
        num_routers = ROOT_NUM_ROUTERS if level == N - 1 else K ** (N - 1)
        for router in range(num_routers):
            table_file = open("%s/%0d_%0d.hex" % (table_prefix, level, router), "w")
            for dest_endpoint in range(K ** N):
                if level == N - 1:
                    if N == 1:
                        dest_port = dest_endpoint % K
                    else:
                        # Root level: only down ports (0 to 2*K-1)
                        target_val = (dest_endpoint // (K ** (N - 1))) % K
                        # Distribute traffic using lower bits of destination
                        b = (dest_endpoint // (K ** (N - 2))) % 2
                        dest_port = 2 * target_val + b
                else:
                    # Check if dest_endpoint is in the subtree of switch (level, router)
                    is_in_subtree = True
                    for check_level in range(level, N - 1):
                        dest_digit = (dest_endpoint // (K ** (check_level + 1))) % K
                        router_digit = (router // (K ** check_level)) % K
                        if dest_digit != router_digit:
                            is_in_subtree = False
                            break
                    
                    if is_in_subtree:
                        # Route down: port is d_level
                        dest_port = (dest_endpoint // (K ** level)) % K
                    else:
                        # Route up: port is K + p_up.
                        # We use (dest_endpoint // (K ** level)) % K to distribute traffic
                        upward_port_offset = (dest_endpoint // (K ** level)) % K
                        dest_port = K + upward_port_offset
                table_file.write("%x\n" % (dest_port))
            table_file.close()
