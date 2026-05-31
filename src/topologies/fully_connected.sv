/**
 * @file fully_connected.sv
 *
 * @brief Fully connected NoC with native interface and concentration
 *
 * @author Antigravity
 *
 */

module fully_connected #(
    parameter NUM_ROUTERS = 3,
    parameter CONCENTRATION_FACTOR = 1,
    parameter DEST_WIDTH = 4,
    parameter FLIT_WIDTH = 256,
    parameter FLIT_BUFFER_DEPTH = 2,
    parameter PIPELINE_LINKS = 0,
    parameter ROUTING_TABLE_PREFIX = "routing_tables/fully_connected_3x1/",
    parameter bit DISABLE_SELFLOOP = 1,
    parameter string OPTIMIZE_FOR_ROUTING = "MINIMAL",
    parameter bit ROUTER_PIPELINE_ROUTE_COMPUTE = 1,
    parameter bit ROUTER_PIPELINE_ARBITER = 0,
    parameter bit ROUTER_PIPELINE_OUTPUT = 0,
    parameter bit ROUTER_FORCE_MLAB = 0
) (
    input   wire    clk,
    input   wire    rst_n,

    input   wire    [FLIT_WIDTH - 1 : 0]    data_in     [NUM_ROUTERS * CONCENTRATION_FACTOR],
    input   wire    [DEST_WIDTH - 1 : 0]    dest_in     [NUM_ROUTERS * CONCENTRATION_FACTOR],
    input   wire                            is_tail_in  [NUM_ROUTERS * CONCENTRATION_FACTOR],
    input   wire                            send_in     [NUM_ROUTERS * CONCENTRATION_FACTOR],
    output  logic                           credit_out  [NUM_ROUTERS * CONCENTRATION_FACTOR],

    output  logic   [FLIT_WIDTH - 1 : 0]    data_out    [NUM_ROUTERS * CONCENTRATION_FACTOR],
    output  logic   [DEST_WIDTH - 1 : 0]    dest_out    [NUM_ROUTERS * CONCENTRATION_FACTOR],
    output  logic                           is_tail_out [NUM_ROUTERS * CONCENTRATION_FACTOR],
    output  logic                           send_out    [NUM_ROUTERS * CONCENTRATION_FACTOR],
    input   wire                            credit_in   [NUM_ROUTERS * CONCENTRATION_FACTOR]
);

    localparam NUM_PORTS = CONCENTRATION_FACTOR + NUM_ROUTERS - 1;

    // Declare packed router input and output ports
    logic   [FLIT_WIDTH - 1 : 0]       data_router_in   [NUM_ROUTERS][NUM_PORTS];
    logic   [DEST_WIDTH - 1 : 0]       dest_router_in   [NUM_ROUTERS][NUM_PORTS];
    logic                           is_tail_router_in   [NUM_ROUTERS][NUM_PORTS];
    logic                              send_router_in   [NUM_ROUTERS][NUM_PORTS];
    logic                            credit_router_out  [NUM_ROUTERS][NUM_PORTS];

    logic   [FLIT_WIDTH - 1 : 0]       data_router_out  [NUM_ROUTERS][NUM_PORTS];
    logic   [DEST_WIDTH - 1 : 0]       dest_router_out  [NUM_ROUTERS][NUM_PORTS];
    logic                           is_tail_router_out  [NUM_ROUTERS][NUM_PORTS];
    logic                              send_router_out  [NUM_ROUTERS][NUM_PORTS];
    logic                            credit_router_in   [NUM_ROUTERS][NUM_PORTS];

    // Declare intermediate pipeline link signals
    logic   [FLIT_WIDTH - 1 : 0]       data_link_in     [NUM_ROUTERS][NUM_PORTS];
    logic   [DEST_WIDTH - 1 : 0]       dest_link_in     [NUM_ROUTERS][NUM_PORTS];
    logic                           is_tail_link_in     [NUM_ROUTERS][NUM_PORTS];
    logic                              send_link_in     [NUM_ROUTERS][NUM_PORTS];
    logic                            credit_link_out    [NUM_ROUTERS][NUM_PORTS];

    logic   [FLIT_WIDTH - 1 : 0]       data_link_out    [NUM_ROUTERS][NUM_PORTS];
    logic   [DEST_WIDTH - 1 : 0]       dest_link_out    [NUM_ROUTERS][NUM_PORTS];
    logic                           is_tail_link_out    [NUM_ROUTERS][NUM_PORTS];
    logic                              send_link_out    [NUM_ROUTERS][NUM_PORTS];
    logic                            credit_link_in     [NUM_ROUTERS][NUM_PORTS];

    // Connect local ports and network links
    always_comb begin
        int idx;
        for (int i = 0; i < NUM_ROUTERS; i++) begin
            // 1. Connect local endpoints (ports 0 to CONCENTRATION_FACTOR - 1)
            for (int c = 0; c < CONCENTRATION_FACTOR; c++) begin
                idx = i * CONCENTRATION_FACTOR + c;

                // Inputs to routers from NoC inputs
                data_router_in   [i][c] = data_in    [idx];
                dest_router_in   [i][c] = dest_in    [idx];
                is_tail_router_in[i][c] = is_tail_in [idx];
                send_router_in   [i][c] = send_in    [idx];
                credit_out       [idx]  = credit_router_out[i][c];

                // Outputs from NoC from routers
                data_out         [idx]  = data_router_out [i][c];
                dest_out         [idx]  = dest_router_out [i][c];
                is_tail_out      [idx]  = is_tail_router_out[i][c];
                send_out         [idx]  = send_router_out [i][c];
                credit_router_in [i][c] = credit_in   [idx];
            end

            // 2. Connect network links to output variables of this router
            for (int p = CONCENTRATION_FACTOR; p < NUM_PORTS; p++) begin
                data_link_in   [i][p] = data_router_out[i][p];
                dest_link_in   [i][p] = dest_router_out[i][p];
                is_tail_link_in[i][p] = is_tail_router_out[i][p];
                send_link_in   [i][p] = send_router_out[i][p];
                credit_router_in[i][p] = credit_link_out[i][p];
            end
        end
    end

    // Connect pipeline link outputs to destination router inputs.
    // This requires another always_comb to avoid cyclic/Modelsim timing loops or delay issues
    always_comb begin
        int j;
        int q;
        // Initialize default values for network inputs of all routers to avoid latches
        for (int i = 0; i < NUM_ROUTERS; i++) begin
            for (int p = CONCENTRATION_FACTOR; p < NUM_PORTS; p++) begin
                data_router_in   [i][p] = '0;
                dest_router_in   [i][p] = '0;
                is_tail_router_in[i][p] = '0;
                send_router_in   [i][p] = '0;
                credit_link_in   [i][p] = '0;
            end
        end

        for (int i = 0; i < NUM_ROUTERS; i++) begin
            for (int p = CONCENTRATION_FACTOR; p < NUM_PORTS; p++) begin
                // Target router j and destination port q
                j = (p - CONCENTRATION_FACTOR < i) ? (p - CONCENTRATION_FACTOR) : (p - CONCENTRATION_FACTOR + 1);
                q = (i < j) ? (CONCENTRATION_FACTOR + i) : (CONCENTRATION_FACTOR + i - 1);

                data_router_in   [j][q] = data_link_out[i][p];
                dest_router_in   [j][q] = dest_link_out[i][p];
                is_tail_router_in[j][q] = is_tail_link_out[i][p];
                send_router_in   [j][q] = send_link_out[i][p];
                credit_link_in   [i][p] = credit_router_out[j][q];
            end
        end
    end

    // Generate routers
    generate begin: router_gen
        genvar i, j, k;
        for (i = 0; i < NUM_ROUTERS; i = i + 1) begin: for_routers
            // Generate routing table file name
            localparam string routing_table = $sformatf("%s%0d.hex", ROUTING_TABLE_PREFIX, i);

            bit DISABLE_TURNS[NUM_PORTS][NUM_PORTS];
            for (j = 0; j < NUM_PORTS; j = j + 1) begin
                for (k = 0; k < NUM_PORTS; k = k + 1) begin
                    if ((DISABLE_SELFLOOP == 1) && (j == k) && (j < CONCENTRATION_FACTOR)) begin
                        assign DISABLE_TURNS[j][k] = 1;
                    end else if ((OPTIMIZE_FOR_ROUTING == "MINIMAL") && (j >= CONCENTRATION_FACTOR) && (k >= CONCENTRATION_FACTOR)) begin
                        // Block network-to-network turns: packets arriving from
                        // another router should only exit via local endpoints,
                        // never be forwarded to a third router.
                        assign DISABLE_TURNS[j][k] = 1;
                    end else begin
                        assign DISABLE_TURNS[j][k] = 0;
                    end
                end
            end

            // Instantiate router
            router #(
                .NOC_NUM_ENDPOINTS      (NUM_ROUTERS * CONCENTRATION_FACTOR),
                .ROUTING_TABLE_HEX      (routing_table),
                .NUM_INPUTS             (NUM_PORTS),
                .NUM_OUTPUTS            (NUM_PORTS),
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

                .data_in        (   data_router_in [i]),
                .dest_in        (   dest_router_in [i]),
                .is_tail_in     (is_tail_router_in [i]),
                .send_in        (   send_router_in [i]),
                .credit_out     ( credit_router_out[i]),

                .data_out       (   data_router_out[i]),
                .dest_out       (   dest_router_out[i]),
                .is_tail_out    (is_tail_router_out[i]),
                .send_out       (   send_router_out[i]),
                .credit_in      ( credit_router_in [i]),

                .DISABLE_TURNS  (DISABLE_TURNS)
            );
        end
    end
    endgenerate

    // Generate pipeline links
    generate begin: links_gen
        genvar i, p;
        for (i = 0; i < NUM_ROUTERS; i = i + 1) begin: for_routers
            for (p = CONCENTRATION_FACTOR; p < NUM_PORTS; p = p + 1) begin: for_ports
                noc_pipeline_link #(
                    .NUM_PIPELINE(PIPELINE_LINKS),
                    .FLIT_WIDTH(FLIT_WIDTH),
                    .DEST_WIDTH(DEST_WIDTH))
                link_inst (
                    .clk         (clk),

                    .data_in     (data_link_in[i][p]),
                    .dest_in     (dest_link_in[i][p]),
                    .is_tail_in  (is_tail_link_in[i][p]),
                    .send_in     (send_link_in[i][p]),
                    .credit_out  (credit_link_out[i][p]),

                    .data_out    (data_link_out[i][p]),
                    .dest_out    (dest_link_out[i][p]),
                    .is_tail_out (is_tail_link_out[i][p]),
                    .send_out    (send_link_out[i][p]),
                    .credit_in   (credit_link_in[i][p])
                );
            end
        end
    end
    endgenerate

endmodule: fully_connected
