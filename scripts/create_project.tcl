set script_dir [file dirname [file normalize [info script]]]
set repo_root [file normalize [file join $script_dir ..]]
set build_root [file join $repo_root build]
set project_dir [file join $build_root uvm_trial]
set project_file [file join $project_dir uvm_trial.xpr]

file mkdir $build_root
create_project uvm_trial $project_dir -part xc7z020clg400-1 -force
set_property target_language Verilog [current_project]
set_property simulator_language Mixed [current_project]

set rtl_files [glob -nocomplain [file join $repo_root rtl *.sv]]
add_files -norecurse -fileset sources_1 $rtl_files
add_files -norecurse -fileset sources_1 [file join $repo_root uvm renewal_uvm_wrapper.sv]

foreach ip_name {
    axi_vip_0
    axi_vip_1
    axi_interconnect_0
    axi_apb_bridge_0
} {
    import_ip -files [file join $repo_root vivado ip $ip_name ${ip_name}.xci]
}

set_property top renewal_uvm_wrapper [get_filesets sources_1]

add_files -norecurse -fileset sim_1 [list \
    [file join $repo_root uvm renewal_result_if.sv] \
    [file join $repo_root uvm renewal_uvm_pkg.sv] \
    [file join $repo_root uvm renewal_uvm_TB.sv] \
]
set_property include_dirs [list [file join $repo_root uvm]] [get_filesets sim_1]
set_property top renewal_uvm_TB [get_filesets sim_1]
set_property top_lib xil_defaultlib [get_filesets sim_1]
set_property xsim.simulate.runtime {all} [get_filesets sim_1]
set_property -dict [list \
    xsim.compile.xvlog.more_options {-L uvm} \
    xsim.elaborate.xelab.more_options {-L uvm} \
    xsim.simulate.xsim.more_options {-sv_seed 20} \
] [get_filesets sim_1]

update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
generate_target all [get_ips]

puts "Created Vivado project: $project_file"
close_project
