`timescale 1ns/1ps

package uvm_pkg;
    typedef enum int { UVM_NONE = 0, UVM_LOW = 100, UVM_MEDIUM = 200 } uvm_verbosity;

typedef enum bit {UVM_PASSIVE = 0, UVM_ACTIVE = 1}uvm_active_passive_enum;

class uvm_config_db #(type T = int);
  static T db [string];
  static function void set(string inst_name, string field_name, T val);
    db[{inst_name,".",field_name}] = val;
  endfunction
  static function bit get(string inst_name, string field_name, output T val);
    string key = {inst_name,".",field_name};
    if (db.exists(key)) begin
      val = db[key];
      return 1;
    end 
    return 0;
  endfunction
endclass

class uvm_factory ;
  static string type_overrides[string];
  static function void set_type_override(string orig_type, string override_type);
    type_overrides[orig_type] = override_type;
    $display("[uvm factory] type override registered: %s-> %s", orig_type, override_type);
  endfunction
  
  static function string get_type_name(string orig_type);
    if(type_overrides.exists(orig_type)) return type_overrides[orig_type];
    return orig_type;
  endfunction
endclass


    class uvm_void;
    endclass

    class uvm_object extends uvm_void;
        string name;
        function new(string name = "");
            this.name = name;
        endfunction
        virtual function string get_name(); return name; endfunction
    endclass

    class uvm_phase extends uvm_object;
        int objection_count = 0;
        function new(string name = ""); super.new(name); endfunction
        function void raise_objection(uvm_object obj, string desc = "");
            objection_count++;
        endfunction
        function void drop_objection(uvm_object obj, string desc = "");
            if (objection_count > 0) objection_count--;
        endfunction
        task wait_done();
            #20ns;
            wait (objection_count == 0);
        endtask
    endclass

    class uvm_component extends uvm_object;
        uvm_component parent;
        static uvm_component all_components[$];
        function new(string name = "", uvm_component parent = null);
            super.new(name);
            this.parent = parent;
            all_components.push_back(this);
        endfunction
        virtual function void build_phase(uvm_phase phase); endfunction
        virtual function void connect_phase(uvm_phase phase); endfunction
        virtual task run_phase(uvm_phase phase); endtask
        virtual function void report_phase(uvm_phase phase); endfunction
    endclass

    class uvm_sequence_item extends uvm_object;
        function new(string name = "seq_item"); super.new(name); endfunction
    endclass

    class uvm_sequencer extends uvm_component;
        mailbox #(uvm_sequence_item) req_mbx;
        mailbox #(bit)               rsp_mbx;
        function new(string name = "", uvm_component parent = null);
            super.new(name, parent);
            req_mbx = new();
            rsp_mbx = new();
        endfunction
    endclass

    class uvm_sequence extends uvm_object;
        uvm_sequencer m_sequencer;
        function new(string name = "uvm_sequence");
            super.new(name);
        endfunction
        task start_item(uvm_sequence_item item);
        endtask
        task finish_item(uvm_sequence_item item);
            bit done;
            m_sequencer.req_mbx.put(item);
            m_sequencer.rsp_mbx.get(done);
        endtask
        virtual task body(); endtask
        task start(uvm_sequencer seqr);
            m_sequencer = seqr;
            body();
        endtask
    endclass

    virtual class uvm_subscriber #(type T = uvm_sequence_item) extends uvm_component;
        function new(string name = "", uvm_component parent = null);
            super.new(name, parent);
        endfunction
        pure virtual function void write(T t);
    endclass

    class uvm_analysis_port #(type T = uvm_sequence_item) extends uvm_object;
        uvm_subscriber #(T) subscribers[$];
        function new(string name = "", uvm_component parent = null);
            super.new(name);
        endfunction
        function void connect(uvm_subscriber #(T) sub);
            subscribers.push_back(sub);
        endfunction
        function void write(T t);
            foreach (subscribers[i]) subscribers[i].write(t);
        endfunction
    endclass

    class uvm_driver extends uvm_component;
        mailbox #(uvm_sequence_item) seq_item_port;
        mailbox #(bit)               seq_item_rsp_port;
        function new(string name = "", uvm_component parent = null);
            super.new(name, parent);
        endfunction
    endclass

    class uvm_monitor extends uvm_component;
        function new(string name = "", uvm_component parent = null);
            super.new(name, parent);
        endfunction
    endclass

    class uvm_env extends uvm_component;
        function new(string name = "", uvm_component parent = null);
            super.new(name, parent);
        endfunction
    endclass

    class uvm_test extends uvm_component;
        function new(string name = "", uvm_component parent = null);
            super.new(name, parent);
        endfunction
    endclass

    task automatic run_test(string test_name = "");
        uvm_phase phase = new("uvm_main_phase");
        $display("[UVM_INFO] Starting UVM Phases for %s...", test_name);
        foreach (uvm_component::all_components[i])
            uvm_component::all_components[i].build_phase(phase);
        foreach (uvm_component::all_components[i])
            uvm_component::all_components[i].connect_phase(phase);
        foreach (uvm_component::all_components[i]) begin
            automatic int idx = i;
            fork
                uvm_component::all_components[idx].run_phase(phase);
            join_none
        end
        phase.wait_done();
        foreach (uvm_component::all_components[i])
            uvm_component::all_components[i].report_phase(phase);
        $finish;
    endtask
endpackage

import uvm_pkg::*;

class apb_seq_item extends uvm_sequence_item;
    rand bit        pwrite;
    rand bit [3:0]  paddr;
    rand bit [31:0] pwdata;
    bit [31:0] prdata;
  
  bit upper_bank_only;
  
  function void post_randomize();
    if (upper_bank_only)
      paddr = 4'h8 | paddr[2:0];
    if (pwrite) begin
      pwdata[1:0] = 2'b00;
      if (paddr != 4'h0 && pwdata == 32'h0)
        pwdata = 32'h0000_0004;
    end
  endfunction
  
    function new(string name = "apb_seq_item"); super.new(name); endfunction
    function string convert2string();
        return $sformatf("pwrite=%0b paddr=0x%0h pwdata=0x%08h prdata=0x%08h",
                         pwrite, paddr, pwdata, prdata);
    endfunction
endclass

class apb_full_sweep_seq extends uvm_sequence;
    function new(string name = "apb_full_sweep_seq");
        super.new(name);
    endfunction

    virtual task body();
        apb_seq_item req;
        $display("[UVM_SEQ] Starting Full 16-Address Sweep Sequence...");
        for (int addr = 0; addr < 16; addr++) begin
            req = new(); req.pwrite = 1; req.paddr = addr[3:0]; req.pwdata = 32'hCAFE_0000 + addr;
            start_item(req);
            finish_item(req);

            req = new(); req.pwrite = 0; req.paddr = addr[3:0];
            start_item(req);
            finish_item(req);
        end
    endtask
endclass

class apb_random_burst_seq extends uvm_sequence;
    int num_txns = 24;
    function new(string name = "apb_random_burst_seq");
        super.new(name);
    endfunction

    virtual task body();
        apb_seq_item req;
        $display("[UVM_SEQ] Starting Random Burst Sequence (%0d pairs)...", num_txns);
        repeat (num_txns) begin
            bit [3:0] r_addr = 4'($urandom_range(0, 15));
            req = new(); req.pwrite = 1; req.paddr = r_addr; req.pwdata = $urandom();
            start_item(req);
            finish_item(req);

            req = new(); req.pwrite = 0; req.paddr = r_addr;
            start_item(req);
            finish_item(req);
        end
    endtask
endclass
          
          class apb_err_inject_seq extends apb_random_burst_seq;
            function new(string name = "apb_err_inject_seq");
              super.new(name);
              num_txns = 16;
            endfunction
            
            virtual task body();
              apb_seq_item req;
              $display("[UVM_SEQ] [FACTORY OVERRIDE ACTIVE] running error (%0d pairs)...", num_txns);
              repeat (num_txns) begin
                bit [3:0] r_addr = 4'($urandom_range(0, 15));
                req = new();req.pwrite = 1;req.paddr = r_addr;req.pwdata = 32'hDEAD_BEEF;
                start_item(req);finish_item(req);
                
                req = new();req.pwrite = 0;req.paddr = r_addr;
                start_item(req);finish_item(req);
              end
            endtask
          endclass
          
    class apb_constrained_seq extends uvm_sequence;
      function new(string name = "apb_constrained_seq");
        super.new(name);
      endfunction
      
      virtual task body();
        apb_seq_item req;
         $display("[UVM_SEQ] Starting Constrained Random Sequence (randc + inline constraints)...");
        repeat (16) begin
          req = new();
          req.upper_bank_only = 1;
          if (!req.randomize())
            $fatal(1, "[UVM_SEQ] write randomization failed..");
          req.pwrite = 1'b1;req.post_randomize();
          start_item(req);finish_item(req);
          begin
            bit [3:0] target_addr = req.paddr;
            req = new();
            req.pwrite = 1'b0;
            req.paddr = target_addr;
            start_item(req); finish_item(req);
          end
        end
      endtask
    endclass
    

          class apb_corner_case_seq extends uvm_sequence;
            function new(string name = "apb_corner_case_seq");
              super.new(name);
            endfunction
            
            virtual task body();
              apb_seq_item req;
              bit [31:0] patterns[0:3] = '{32'h0000_0000, 32'hFFFF_FFFF, 32'hAAAA_5555, 32'h5555_AAAA};
              $display("[UVM_SEQ] starting corner case data pattern sequence(0x0 & 0xF...");
              foreach (patterns[i]) begin
                req = new();req.pwrite = 1;req.paddr = 4'h0;req.pwdata = patterns[i];
                start_item(req);finish_item(req);
                req = new();req.pwrite = 0;req.paddr = 4'h0;
                start_item(req);finish_item(req);
                
                req = new();req.pwrite = 1;req.paddr = 4'hF;req.pwdata = ~patterns[i];
                start_item(req);finish_item(req);
                req = new();req.pwrite = 0;req.paddr = 4'hF;
                start_item(req);finish_item(req);
              end
            endtask
          endclass
          
          class apb_regression_vseq extends uvm_sequence;
            function new(string name = "apb_regression_vseq");
              super.new(name);
            endfunction
            
            virtual task body();
              apb_full_sweep_seq sweep_seq = new("sweep_seq");
              apb_corner_case_seq corner_seq = new("corner_seq");
              apb_random_burst_seq random_seq = new("randon_seq");
              apb_constrained_seq constr_seq = new("constr_seq");
              
              if(uvm_factory::get_type_name("apb_random_burst_seq") == ("apb_err_inject_seq")) begin
                apb_err_inject_seq err_seq = new("err_seq");
                random_seq = err_seq;
              end else begin
                random_seq = new("random_seq");
                random_seq.num_txns = 24;
              end
              
              $display("[UVM_VSEQ] launching full apb regression virtual sequence");
              sweep_seq.start(m_sequencer);
              corner_seq.start(m_sequencer);
              random_seq.start(m_sequencer);
              constr_seq.start(m_sequencer);
              $display("[UVM_VSEQ] completed full apb regression virtual sequence");
            endtask
          endclass
          
class apb_uvm_driver extends uvm_driver;
    mailbox #(apb_seq_item) drv2pin_mbx;
    mailbox #(bit)          pin_done_mbx;

    function new(string name = "drv", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    virtual task run_phase(uvm_phase phase);
        uvm_sequence_item base_req;
        apb_seq_item req;
        bit ack;
        forever begin
            seq_item_port.get(base_req);
            if ($cast(req, base_req)) begin
                drv2pin_mbx.put(req);
                pin_done_mbx.get(ack);
            end
            seq_item_rsp_port.put(1'b1);
        end
    endtask
endclass

class apb_uvm_monitor extends uvm_monitor;
    mailbox #(apb_seq_item) pin2mon_mbx;
    uvm_analysis_port #(apb_seq_item) ap;

    function new(string name = "mon", uvm_component parent = null);
        super.new(name, parent);
        ap = new("ap", this);
    endfunction

    virtual task run_phase(uvm_phase phase);
        apb_seq_item obs;
        forever begin
            pin2mon_mbx.get(obs);
            ap.write(obs);
        end
    endtask
endclass

class apb_uvm_scoreboard extends uvm_subscriber #(apb_seq_item);
    bit [31:0] ref_mem [0:15];
    int pass_cnt = 0;
    int fail_cnt = 0;

    function new(string name = "sb", uvm_component parent = null);
        super.new(name, parent);
        foreach (ref_mem[i]) ref_mem[i] = 32'h0;
    endfunction

    virtual function void write(apb_seq_item t);
        if (t.pwrite) begin
            ref_mem[t.paddr] = t.pwdata;
            $display("[UVM_SB] WRITE | %s", t.convert2string());
        end else begin
            if (t.prdata === ref_mem[t.paddr]) begin
                pass_cnt++;
                $display("[UVM_SB] PASS  | %s (Exp=0x%08h)", t.convert2string(), ref_mem[t.paddr]);
            end else begin
                fail_cnt++;
                $error("[UVM_SB] FAIL  | %s (Exp=0x%08h)", t.convert2string(), ref_mem[t.paddr]);
            end
        end
    endfunction

    virtual function void report_phase(uvm_phase phase);
        $display("\n====================================================");
        $display("       DAY 12 UVM SEQUENCE SCOREBOARD REPORT        ");
        $display("  PASSED: %0d   |   FAILED: %0d", pass_cnt, fail_cnt);
        $display("====================================================\n");
    endfunction
endclass
          
          class apb_uvm_coverage extends uvm_subscriber #(apb_seq_item);
            int addr_bins [0:15];
            int op_bins [0:1];
            int cross_bins [0:1][0:15];
            int total_samples = 0;
            
            function new(string name = "cov", uvm_component parent = null);
              super.new(name, parent);
              foreach (addr_bins[i]) addr_bins[i] = 0;
              foreach (op_bins[i]) op_bins[i] = 0;
              foreach(cross_bins[o, a]) cross_bins[o][a] = 0;
            endfunction
            
            virtual function void write(apb_seq_item t);
              total_samples++;
              addr_bins[t.paddr]++;
              op_bins[t.pwrite]++;
              cross_bins[t.pwrite][t.paddr]++;
            endfunction
            
            virtual function void report_phase(uvm_phase phase);
              int addr_hit = 0;int op_hit = 0;int cross_hit = 0;
              real addr_cov, op_cov, cross_cov, total_cov;
              
              for(int a=0;a<16;a++) if(addr_bins[a]>0) addr_hit++;
              for(int o=0;o<2;o++) if(op_bins[o]>0) op_hit++;
              for(int o=0;o<2;o++)
                for(int a=0;a<16;a++)
                  if(cross_bins[o][a]>0) cross_hit++;
              
              addr_cov = (addr_hit/16.0)*100.0;
              op_cov = (op_hit/2.0)*100.0;
              cross_cov = (cross_hit/32.0)*100.0;
              total_cov = (addr_cov + op_cov + cross_cov)/3.0;
              
              $display("====================================================");
        $display("       DAY 13 FUNCTIONAL COVERAGE REPORT            ");
        $display("  Total Transactions Sampled : %0d", total_samples);
        $display("  CP_ADDR  (16 Addr Bins)    : %0d/16 (%.1f%%)", addr_hit, addr_cov);
        $display("  CP_OP    (READ & WRITE)    : %0d/2  (%.1f%%)", op_hit, op_cov);
        $display("  CROSS_ADDR_X_OP (32 Bins)  : %0d/32 (%.1f%%)", cross_hit, cross_cov);
              $display("  OVERALL FUNCTIONAL COVERAGE: %.1f%%", total_cov);
        $display("====================================================\n");
            endfunction
          endclass
         
          class apb_uvm_agent extends uvm_component;
            uvm_active_passive_enum is_active = UVM_ACTIVE;
            uvm_sequencer seqr;
            apb_uvm_driver drv;
            apb_uvm_monitor mon;
            
            function new(string name = "agent", uvm_component parent = null);
              super.new(name, parent);
            endfunction
            
            virtual function void build_phase(uvm_phase phase);
              void'(uvm_config_db#(uvm_active_passive_enum)::get("env.agent","is_active", is_active));
                    $display("[UVM_AGENT] building %s in %s mode",name, (is_active = UVM_ACTIVE) ? "UVM_ACTIVE": "UVM_PASSIVE");
                    
                    mon = new("mon", this);
                    if(is_active == UVM_ACTIVE) begin
                      seqr = new("seqr", this);
                      drv = new("drv", this);
                    end
                    endfunction
                    
                    virtual function void connect_phase(uvm_phase phase);
                      if(is_active == UVM_ACTIVE) begin
                        drv.seq_item_port = seqr.req_mbx;
                        drv.seq_item_rsp_port = seqr.rsp_mbx;
                      end
                    endfunction
                    endclass
                    
                  
                      
                    
class apb_uvm_env extends uvm_env;
  apb_uvm_agent agent;
    apb_uvm_scoreboard sb;
  apb_uvm_coverage cov;

    function new(string name = "env", uvm_component parent = null);
        super.new(name, parent);
    endfunction

    virtual function void build_phase(uvm_phase phase);
      agent = new("agent", this);
        sb   = new("sb",   this);
      cov = new("cov", this);
    endfunction

    virtual function void connect_phase(uvm_phase phase);
      agent.mon.ap.connect(sb);
      agent.mon.ap.connect(cov);
    endfunction
endclass

class apb_base_test extends uvm_test;
    apb_uvm_env env;
    mailbox #(apb_seq_item) drv2pin_mbx;
    mailbox #(bit)          pin_done_mbx;
  mailbox #(apb_seq_item) pin2mon_mbx;
function new(string name = "apb_base_test", uvm_component parent = null);
super.new(name, parent);
endfunction
virtual function void build_phase(uvm_phase phase);
  uvm_config_db #(uvm_active_passive_enum)::set("env_agent","is_active", UVM_ACTIVE);
  uvm_factory::set_type_override("apb_random_burst_seq", "apb_err_inject_seq");
env = new("env", this);
endfunction
virtual function void connect_phase(uvm_phase phase);
 if (env.agent.is_active == UVM_ACTIVE) begin
            env.agent.drv.drv2pin_mbx  = drv2pin_mbx;
            env.agent.drv.pin_done_mbx = pin_done_mbx;
        end
        env.agent.mon.pin2mon_mbx = pin2mon_mbx;
    endfunction
virtual task run_phase(uvm_phase phase);
  apb_regression_vseq vseq = new("vseq");
  phase.raise_objection(this, "Running Agent+ configdb regression");
  vseq.start(env.agent.seqr);
  #20ns;  
  phase.drop_objection(this, "Finished Agent + configdb regression");
endtask
endclass
module testbench;
logic        pclk = 0;
logic        presetn = 0;
logic        psel = 0;
logic        penable = 0;
logic        pwrite = 0;
logic [3:0]  paddr = 0;
logic [31:0] pwdata = 0;
wire  [31:0] prdata;
wire         pready;
wire         pslverr;
always #5ns pclk = ~pclk;
  
apb_slave #(.ADDR_WIDTH(4),.DATA_WIDTH(32)) u_dut (
.pclk(pclk), .presetn(presetn), .psel(psel),
.penable(penable), .pwrite(pwrite), .paddr(paddr),
.pwdata(pwdata), .prdata(prdata), .pready(pready),
.pslverr(pslverr)
);
  
  
      property p_apb_setup_to_access;
        @(posedge pclk) disable iff (!presetn)
        ($rose(psel) && !penable) |=> (psel && penable);
    endproperty
    assert property (p_apb_setup_to_access)
        else $error("[SVA_FAIL] APB Setup phase did not transition to Access phase!");

    property p_apb_paddr_stable;
        @(posedge pclk) disable iff (!presetn)
        (psel && penable && !pready) |=> $stable(paddr);
    endproperty
    assert property (p_apb_paddr_stable)
        else $error("[SVA_FAIL] PADDR changed mid-transfer before PREADY!");

    property p_apb_wdata_stable;
        @(posedge pclk) disable iff (!presetn)
        (psel && penable && pwrite && !pready) |=> ($stable(pwrite) && $stable(pwdata));
    endproperty
    assert property (p_apb_wdata_stable)
        else $error("[SVA_FAIL] PWRITE or PWDATA changed mid-transfer!");
    property p_apb_penable_deassert;
        @(posedge pclk) disable iff (!presetn)
        (psel && penable && pready) |=> !penable;
    endproperty
    assert property (p_apb_penable_deassert)
        else $error("[SVA_FAIL] PENABLE stayed high after transfer completed!");
      
mailbox #(apb_seq_item) drv2pin_mbx  = new();
mailbox #(bit)          pin_done_mbx = new();
mailbox #(apb_seq_item) pin2mon_mbx  = new();
initial begin
apb_seq_item req;
apb_seq_item obs;
presetn = 0;
repeat (3) @(posedge pclk);
presetn = 1;
forever begin
drv2pin_mbx.get(req);
@(posedge pclk);
psel    <= 1'b1;
penable <= 1'b0;
pwrite  <= req.pwrite;
paddr   <= req.paddr;
pwdata  <= req.pwdata;
@(posedge pclk);
penable <= 1'b1;
@(posedge pclk);
while (!pready) @(posedge pclk);
#1ps;
obs = new();
obs.pwrite = pwrite;
obs.paddr  = paddr;
obs.pwdata = pwdata;
obs.prdata = prdata;
pin2mon_mbx.put(obs);
psel    <= 1'b0;
penable <= 1'b0;
pin_done_mbx.put(1'b1);
end
end
initial begin
apb_base_test test = new("test");
test.drv2pin_mbx  = drv2pin_mbx;
test.pin_done_mbx = pin_done_mbx;
test.pin2mon_mbx  = pin2mon_mbx;
run_test("apb_base_test");
end
endmodule
