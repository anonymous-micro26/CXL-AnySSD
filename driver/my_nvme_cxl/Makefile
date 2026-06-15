obj-m += my_nvme.o

# KBUILD_EXTRA_SYMBOLS := /path/to/linux/drivers/nvme/host/my_nvme/Module.symvers

all:
	$(MAKE) -C /lib/modules/$(shell uname -r)/build M=$(PWD) modules

clean:
	make -C /lib/modules/$(shell uname -r)/build M=$(PWD) clean
