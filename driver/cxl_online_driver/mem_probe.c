#include <linux/module.h>
#include <linux/init.h>
#include <linux/kernel.h>
#include <linux/slab.h>
#include <linux/memory_hotplug.h>
#include <linux/ioport.h>
#include <linux/device.h>
#include <linux/sched.h>
#include <linux/smp.h>
#include <linux/kthread.h>
#include <linux/delay.h>

#define MEM_BLOCK_SIZE    (2ULL * 1024 * 1024 * 1024ULL) /* 2 GiB */

//int start_block = 6207;
int start_block = 6240;
//int start_block = 137;
module_param(start_block,int,0644);
MODULE_PARM_DESC(start_block,"first memory block number to online");

// int end_block = 147;
// int end_block = 6462;
int end_block = 6270;
module_param(end_block,int,0644);
MODULE_PARM_DESC(end_block,"last memory block number to online");

int target_nid = 1;
module_param(target_nid,int,0644);
MODULE_PARM_DESC(target_nid,"numa node to online memory to");

int online_total = 1;
module_param(online_total,int,0644);
MODULE_PARM_DESC(online_total,"1 for online all memory blocks at the same time, 0 for online them by loop");

static struct task_struct * online_thread = NULL;

static int memory_online_worker(void* arg){
    unsigned int i;
    uint64_t phys;
    int ret;
    pr_info("memory online worker start, online memory %s\n",online_total?"onetime":"by loop");
    if(!online_total){
        for (i = start_block; i <= end_block; i++) {
            phys = (uint64_t)i * MEM_BLOCK_SIZE;

            ret = add_memory(target_nid, phys, MEM_BLOCK_SIZE, MHP_NONE);
            
            if (ret) {
                pr_err("[%s] add_memory_resource failed for block %u: %d\n", __func__, i, ret);
                return ret;
            }
            else{
                pr_info("online memory block %d successfully\n",i);
                ssleep(10);
            }
            pr_info("wake up\n");

        }
    }
    else{

        ret = add_memory(target_nid, start_block * MEM_BLOCK_SIZE, (end_block-start_block+1)* MEM_BLOCK_SIZE, MHP_NONE);
            
        if (ret) {
            pr_err("[%s] add_memory_resource failed for block %u: %d\n", __func__, i, ret);
            return ret;
        }
    }

	pr_info("online memory thread exit\n");
	return 0;
}

static int __init add_mem_to_node_init(void)
{
    online_thread = kthread_create_on_cpu(memory_online_worker, NULL, 1, "online_memory_work/%u");

    if(IS_ERR(online_thread)){
        return PTR_ERR(online_thread);
    }

    wake_up_process(online_thread);

    return 0;
}

static void __exit add_mem_to_node_exit(void)
{
	pr_info("online memory module exit\n");
}

module_init(add_mem_to_node_init);
module_exit(add_mem_to_node_exit);

MODULE_LICENSE("GPL");
MODULE_AUTHOR("anonymous");
MODULE_DESCRIPTION("Hot-online memory blocks to a given NUMA node");
