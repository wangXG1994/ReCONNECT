#!/usr/bin/env python3

import numpy as np
import sys
import os

def generate_table(num_routers, concentration_factor, router_id):
    num_endpoints = num_routers * concentration_factor
    table = np.zeros(num_endpoints, dtype=np.int32)
    for dest in range(num_endpoints):
        r_dest = dest // concentration_factor
        l_dest = dest % concentration_factor
        if r_dest == router_id:
            table[dest] = l_dest
        else:
            if r_dest < router_id:
                table[dest] = concentration_factor + r_dest
            else:
                table[dest] = concentration_factor + r_dest - 1
    return table

if __name__ == "__main__":
    if len(sys.argv) != 4:
        print("Usage: " + sys.argv[0] + " <num_routers> <concentration_factor> <file_prefix>")
        sys.exit(1)

    num_routers = int(sys.argv[1])
    concentration_factor = int(sys.argv[2])
    table_prefix = sys.argv[3]

    if not os.path.exists(table_prefix):
        os.makedirs(table_prefix)

    for i in range(num_routers):
        table = generate_table(num_routers, concentration_factor, i)
        table_file = open("%s%d.hex" % (table_prefix, i), "w")
        for k in range(num_routers * concentration_factor):
            table_file.write("%d\n" % table[k])
        table_file.close()
