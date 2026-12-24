# Test sink for hooks/lib/cmdparse.awk: prints every simple command as 'depth kind class words'.
function cmd_seen(d, k, cls, m, V) { print d " " k " " cls " " join(V, 1, m, " ") }
function cmd_redir(d, kind, target, islit) { if (ENVIRON["CMDP_LIST_REDIR"] == 1) print d " redir " kind " " target }
# the routing report (only called with CMDP_ROUTE=1) is listed as 'node id par kept out' before its command
function cmd_node(id, par, kept, out) { print "node " id " " par " " kept " " out }
