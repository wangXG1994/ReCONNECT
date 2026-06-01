/**
 * @file fat_tree.sv
 *
 * @brief k-ary n-tree Fat Tree NoC with native interface
 *
 * @author Shashank Obla
 * Contact: sobla@andrew.cmu.edu
 *
 */

module fat_tree #(
    parameter K = 2,
    parameter N = 2,
    parameter DEST_WIDTH = 4,
    parameter FLIT_WIDTH = 256,
    parameter FLIT_BUFFER_DEPTH = 2,
    parameter ROUTING_TABLE_PREFIX = "routing_tables/fat_tree_2_2/",
    parameter bit DISABLE_SELFLOOP = 0,
    parameter string OPTIMIZE_FOR_ROUTING = "MINIMAL",
    parameter bit ROUTER_PIPELINE_ROUTE_COMPUTE = 1,
    parameter bit ROUTER_PIPELINE_ARBITER = 0,
    parameter bit ROUTER_PIPELINE_OUTPUT = 0,
    parameter bit ROUTER_FORCE_MLAB = 0
) (
    input   wire    clk,
    input   wire    rst_n,

    input   wire    [FLIT_WIDTH - 1 : 0]    data_in     [K ** N],
    input   wire    [DEST_WIDTH - 1 : 0]    dest_in     [K ** N],
    input   wire                            is_tail_in  [K ** N],
    input   wire                            send_in     [K ** N],
    output  logic                           credit_out  [K ** N],

    output  logic   [FLIT_WIDTH - 1 : 0]    data_out    [K ** N],
    output  logic   [DEST_WIDTH - 1 : 0]    dest_out    [K ** N],
    output  logic                           is_tail_out [K ** N],
    output  logic                           send_out    [K ** N],
    input   wire                            credit_in   [K ** N]
);

    // Pure combinational function to compute powers of K (avoids dynamic '**' operator)
    function automatic int pow_k(int exponent);
        int result = 1;
        for (int loop_idx = 0; loop_idx < exponent; loop_idx = loop_idx + 1) begin
            result = result * K;
        end
        return result;
    endfunction

    // Root level configuration parameters
    localparam ROOT_NUM_ROUTERS = (N == 1) ? 1 : ((K ** (N - 1)) / 2);
    localparam ROOT_RADIX = (N == 1) ? K : (2 * K);

    // Disable turns arrays for routers
    bit DISABLE_TURNS_2K[2 * K][2 * K];
    bit DISABLE_TURNS_ROOT[ROOT_RADIX][ROOT_RADIX];
    always_comb begin
        for (int src_port = 0; src_port < 2 * K; src_port = src_port + 1) begin
            for (int dst_port = 0; dst_port < 2 * K; dst_port = dst_port + 1) begin
                if (DISABLE_SELFLOOP && (src_port == dst_port)) begin
                    DISABLE_TURNS_2K[src_port][dst_port] = 1;
                end else if ((OPTIMIZE_FOR_ROUTING == "MINIMAL") && (src_port >= K) && (dst_port >= K)) begin
                    DISABLE_TURNS_2K[src_port][dst_port] = 1;
                end else begin
                    DISABLE_TURNS_2K[src_port][dst_port] = 0;
                end
            end
        end
        for (int src_port = 0; src_port < ROOT_RADIX; src_port = src_port + 1) begin
            for (int dst_port = 0; dst_port < ROOT_RADIX; dst_port = dst_port + 1) begin
                if (DISABLE_SELFLOOP && (src_port == dst_port)) begin
                    DISABLE_TURNS_ROOT[src_port][dst_port] = 1;
                end else begin
                    DISABLE_TURNS_ROOT[src_port][dst_port] = 0;
                end
            end
        end
    end

    // Wires for intermediate level switches (level < N-1)
    logic  [FLIT_WIDTH - 1 : 0]       data_router_in_int[N][K ** (N - 1)][2 * K];
    logic  [DEST_WIDTH - 1 : 0]       dest_router_in_int[N][K ** (N - 1)][2 * K];
    logic                          is_tail_router_in_int[N][K ** (N - 1)][2 * K];
    logic                             send_router_in_int[N][K ** (N - 1)][2 * K];
    logic                           credit_router_in_int[N][K ** (N - 1)][2 * K];

    logic  [FLIT_WIDTH - 1 : 0]      data_router_out_int[N][K ** (N - 1)][2 * K];
    logic  [DEST_WIDTH - 1 : 0]      dest_router_out_int[N][K ** (N - 1)][2 * K];
    logic                         is_tail_router_out_int[N][K ** (N - 1)][2 * K];
    logic                            send_router_out_int[N][K ** (N - 1)][2 * K];
    logic                          credit_router_out_int[N][K ** (N - 1)][2 * K];

    // Wires for root level switches (level == N-1)
    logic  [FLIT_WIDTH - 1 : 0]       data_router_in_root[ROOT_NUM_ROUTERS][ROOT_RADIX];
    logic  [DEST_WIDTH - 1 : 0]       dest_router_in_root[ROOT_NUM_ROUTERS][ROOT_RADIX];
    logic                          is_tail_router_in_root[ROOT_NUM_ROUTERS][ROOT_RADIX];
    logic                             send_router_in_root[ROOT_NUM_ROUTERS][ROOT_RADIX];
    logic                           credit_router_in_root[ROOT_NUM_ROUTERS][ROOT_RADIX];

    logic  [FLIT_WIDTH - 1 : 0]      data_router_out_root[ROOT_NUM_ROUTERS][ROOT_RADIX];
    logic  [DEST_WIDTH - 1 : 0]      dest_router_out_root[ROOT_NUM_ROUTERS][ROOT_RADIX];
    logic                         is_tail_router_out_root[ROOT_NUM_ROUTERS][ROOT_RADIX];
    logic                            send_router_out_root[ROOT_NUM_ROUTERS][ROOT_RADIX];
    logic                          credit_router_out_root[ROOT_NUM_ROUTERS][ROOT_RADIX];

    always_comb begin
        // Initialize all intermediate signals to 0 to prevent latches/X-propagation
        for (int level = 0; level < N; level = level + 1) begin
            for (int router_idx = 0; router_idx < K ** (N - 1); router_idx = router_idx + 1) begin
                for (int port_idx = 0; port_idx < 2 * K; port_idx = port_idx + 1) begin
                    data_router_in_int   [level][router_idx][port_idx] = '0;
                    dest_router_in_int   [level][router_idx][port_idx] = '0;
                    is_tail_router_in_int[level][router_idx][port_idx] = '0;
                    send_router_in_int   [level][router_idx][port_idx] = '0;
                    credit_router_out_int[level][router_idx][port_idx] = '0;
                end
            end
        end
        for (int router_idx = 0; router_idx < ROOT_NUM_ROUTERS; router_idx = router_idx + 1) begin
            for (int port_idx = 0; port_idx < ROOT_RADIX; port_idx = port_idx + 1) begin
                data_router_in_root   [router_idx][port_idx] = '0;
                dest_router_in_root   [router_idx][port_idx] = '0;
                is_tail_router_in_root[router_idx][port_idx] = '0;
                send_router_in_root   [router_idx][port_idx] = '0;
                credit_router_out_root[router_idx][port_idx] = '0;
            end
        end
        for (int endpoint_idx = 0; endpoint_idx < K ** N; endpoint_idx = endpoint_idx + 1) begin
            credit_out [endpoint_idx] = '0;
            data_out   [endpoint_idx] = '0;
            dest_out   [endpoint_idx] = '0;
            is_tail_out[endpoint_idx] = '0;
            send_out   [endpoint_idx] = '0;
        end

        // 1. Connect Leaf Nodes
        for (int leaf_idx = 0; leaf_idx < K ** N; leaf_idx = leaf_idx + 1) begin
            int router_idx;
            int port_idx;
            router_idx = leaf_idx / K;
            port_idx = leaf_idx % K;
            if (N == 1) begin
                data_router_in_root   [router_idx][port_idx] = data_in[leaf_idx];
                dest_router_in_root   [router_idx][port_idx] = dest_in[leaf_idx];
                is_tail_router_in_root[router_idx][port_idx] = is_tail_in[leaf_idx];
                send_router_in_root   [router_idx][port_idx] = send_in[leaf_idx];
                credit_out            [leaf_idx]             = credit_router_in_root[router_idx][port_idx];

                data_out              [leaf_idx]             = data_router_out_root[router_idx][port_idx];
                dest_out              [leaf_idx]             = dest_router_out_root[router_idx][port_idx];
                is_tail_out           [leaf_idx]             = is_tail_router_out_root[router_idx][port_idx];
                send_out              [leaf_idx]             = send_router_out_root[router_idx][port_idx];
                credit_router_out_root[router_idx][port_idx] = credit_in[leaf_idx];
            end else begin
                data_router_in_int    [0][router_idx][port_idx] = data_in[leaf_idx];
                dest_router_in_int    [0][router_idx][port_idx] = dest_in[leaf_idx];
                is_tail_router_in_int [0][router_idx][port_idx] = is_tail_in[leaf_idx];
                send_router_in_int    [0][router_idx][port_idx] = send_in[leaf_idx];
                credit_out            [leaf_idx]                = credit_router_in_int[0][router_idx][port_idx];

                data_out              [leaf_idx]                = data_router_out_int[0][router_idx][port_idx];
                dest_out              [leaf_idx]                = dest_router_out_int[0][router_idx][port_idx];
                is_tail_out           [leaf_idx]                = is_tail_router_out_int[0][router_idx][port_idx];
                send_out              [leaf_idx]                = send_router_out_int[0][router_idx][port_idx];
                credit_router_out_int [0][router_idx][port_idx] = credit_in[leaf_idx];
            end
        end

        // 2. Connect Switch Levels (only if N > 1)
        if (N > 1) begin
            for (int level_idx = 0; level_idx < N - 1; level_idx = level_idx + 1) begin
                for (int switch_idx = 0; switch_idx < K ** (N - 1); switch_idx = switch_idx + 1) begin
                    for (int port_idx = 0; port_idx < K; port_idx = port_idx + 1) begin
                        int target_switch_idx;
                        int target_port_idx;
                        
                        target_port_idx = (switch_idx / pow_k(level_idx)) % K;
                        target_switch_idx = switch_idx - (target_port_idx * pow_k(level_idx)) + (port_idx * pow_k(level_idx));

                        if (level_idx + 1 == N - 1) begin
                            int root_router_idx;
                            int root_port_idx;
                            root_router_idx = (switch_idx * K + port_idx) % ROOT_NUM_ROUTERS;
                            root_port_idx = (switch_idx * K + port_idx) / ROOT_NUM_ROUTERS;

                            // Upward flow
                            data_router_in_root   [root_router_idx][root_port_idx] = data_router_out_int   [level_idx][switch_idx][K + port_idx];
                            dest_router_in_root   [root_router_idx][root_port_idx] = dest_router_out_int   [level_idx][switch_idx][K + port_idx];
                            is_tail_router_in_root[root_router_idx][root_port_idx] = is_tail_router_out_int[level_idx][switch_idx][K + port_idx];
                            send_router_in_root   [root_router_idx][root_port_idx] = send_router_out_int   [level_idx][switch_idx][K + port_idx];
                            credit_router_out_int [level_idx][switch_idx][K + port_idx] = credit_router_in_root[root_router_idx][root_port_idx];

                            // Downward flow
                            data_router_in_int    [level_idx][switch_idx][K + port_idx] = data_router_out_root  [root_router_idx][root_port_idx];
                            dest_router_in_int    [level_idx][switch_idx][K + port_idx] = dest_router_out_root  [root_router_idx][root_port_idx];
                            is_tail_router_in_int [level_idx][switch_idx][K + port_idx] = is_tail_router_out_root[root_router_idx][root_port_idx];
                            send_router_in_int    [level_idx][switch_idx][K + port_idx] = send_router_out_root  [root_router_idx][root_port_idx];
                            credit_router_out_root[root_router_idx][root_port_idx] = credit_router_in_int   [level_idx][switch_idx][K + port_idx];
                        end else begin
                            // Upward flow
                            data_router_in_int   [level_idx + 1][target_switch_idx][target_port_idx] = data_router_out_int   [level_idx][switch_idx][K + port_idx];
                            dest_router_in_int   [level_idx + 1][target_switch_idx][target_port_idx] = dest_router_out_int   [level_idx][switch_idx][K + port_idx];
                            is_tail_router_in_int[level_idx + 1][target_switch_idx][target_port_idx] = is_tail_router_out_int[level_idx][switch_idx][K + port_idx];
                            send_router_in_int   [level_idx + 1][target_switch_idx][target_port_idx] = send_router_out_int   [level_idx][switch_idx][K + port_idx];
                            credit_router_out_int[level_idx][switch_idx][K + port_idx]               = credit_router_in_int  [level_idx + 1][target_switch_idx][target_port_idx];

                            // Downward flow
                            data_router_in_int   [level_idx][switch_idx][K + port_idx]               = data_router_out_int   [level_idx + 1][target_switch_idx][target_port_idx];
                            dest_router_in_int   [level_idx][switch_idx][K + port_idx]               = dest_router_out_int   [level_idx + 1][target_switch_idx][target_port_idx];
                            is_tail_router_in_int[level_idx][switch_idx][K + port_idx]               = is_tail_router_out_int[level_idx + 1][target_switch_idx][target_port_idx];
                            send_router_in_int   [level_idx][switch_idx][K + port_idx]               = send_router_out_int   [level_idx + 1][target_switch_idx][target_port_idx];
                            credit_router_out_int[level_idx + 1][target_switch_idx][target_port_idx] = credit_router_in_int  [level_idx][switch_idx][K + port_idx];
                        end
                    end
                end
            end
        end
    end


    generate begin: gen_fattree_routers
        genvar level_gen_idx, router_gen_idx;

        if (N > 1) begin: g_intermediate_levels
            for (level_gen_idx = 0; level_gen_idx < N - 1; level_gen_idx = level_gen_idx + 1) begin: for_levels
                for (router_gen_idx = 0; router_gen_idx < K ** (N - 1); router_gen_idx = router_gen_idx + 1) begin: for_routers
                    localparam string routing_table = $sformatf("%s/%0d_%0d.hex", ROUTING_TABLE_PREFIX, level_gen_idx, router_gen_idx);
                    router #(
                        .NOC_NUM_ENDPOINTS      (K ** N),
                        .ROUTING_TABLE_HEX      (routing_table),
                        .NUM_INPUTS             (2 * K),
                        .NUM_OUTPUTS            (2 * K),
                        .DEST_WIDTH             (DEST_WIDTH),
                        .FLIT_WIDTH             (FLIT_WIDTH),
                        .FLIT_BUFFER_DEPTH      (FLIT_BUFFER_DEPTH),
                        .PIPELINE_ROUTE_COMPUTE (ROUTER_PIPELINE_ROUTE_COMPUTE),
                        .PIPELINE_ARBITER       (ROUTER_PIPELINE_ARBITER),
                        .PIPELINE_OUTPUT        (ROUTER_PIPELINE_OUTPUT),
                        .FORCE_MLAB             (ROUTER_FORCE_MLAB)
                    ) router_inst (
                        .clk            (clk),
                        .rst_n          (rst_n),

                        .data_in        (data_router_in_int[level_gen_idx][router_gen_idx]),
                        .dest_in        (dest_router_in_int[level_gen_idx][router_gen_idx]),
                        .is_tail_in     (is_tail_router_in_int[level_gen_idx][router_gen_idx]),
                        .send_in        (send_router_in_int[level_gen_idx][router_gen_idx]),
                        .credit_out     (credit_router_in_int[level_gen_idx][router_gen_idx]),

                        .data_out       (data_router_out_int[level_gen_idx][router_gen_idx]),
                        .dest_out       (dest_router_out_int[level_gen_idx][router_gen_idx]),
                        .is_tail_out    (is_tail_router_out_int[level_gen_idx][router_gen_idx]),
                        .send_out       (send_router_out_int[level_gen_idx][router_gen_idx]),
                        .credit_in      (credit_router_out_int[level_gen_idx][router_gen_idx]),

                        .DISABLE_TURNS  (DISABLE_TURNS_2K)
                    );
                end
            end
        end

        for (router_gen_idx = 0; router_gen_idx < ROOT_NUM_ROUTERS; router_gen_idx = router_gen_idx + 1) begin: for_root_routers
            localparam string routing_table = $sformatf("%s/%0d_%0d.hex", ROUTING_TABLE_PREFIX, N - 1, router_gen_idx);
            router #(
                .NOC_NUM_ENDPOINTS      (K ** N),
                .ROUTING_TABLE_HEX      (routing_table),
                .NUM_INPUTS             (ROOT_RADIX),
                .NUM_OUTPUTS            (ROOT_RADIX),
                .DEST_WIDTH             (DEST_WIDTH),
                .FLIT_WIDTH             (FLIT_WIDTH),
                .FLIT_BUFFER_DEPTH      (FLIT_BUFFER_DEPTH),
                .PIPELINE_ROUTE_COMPUTE (ROUTER_PIPELINE_ROUTE_COMPUTE),
                .PIPELINE_ARBITER       (ROUTER_PIPELINE_ARBITER),
                .PIPELINE_OUTPUT        (ROUTER_PIPELINE_OUTPUT),
                .FORCE_MLAB             (ROUTER_FORCE_MLAB)
            ) router_inst (
                .clk            (clk),
                .rst_n          (rst_n),

                .data_in        (data_router_in_root[router_gen_idx]),
                .dest_in        (dest_router_in_root[router_gen_idx]),
                .is_tail_in     (is_tail_router_in_root[router_gen_idx]),
                .send_in        (send_router_in_root[router_gen_idx]),
                .credit_out     (credit_router_in_root[router_gen_idx]),

                .data_out       (data_router_out_root[router_gen_idx]),
                .dest_out       (dest_router_out_root[router_gen_idx]),
                .is_tail_out    (is_tail_router_out_root[router_gen_idx]),
                .send_out       (send_router_out_root[router_gen_idx]),
                .credit_in      (credit_router_out_root[router_gen_idx]),

                .DISABLE_TURNS  (DISABLE_TURNS_ROOT)
            );
        end
    end
    endgenerate

endmodule: fat_tree
