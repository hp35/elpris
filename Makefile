#
# Makefile for managing installation and cleanup.
#
# Copyright (C) 1996-2025 under GPLv3, Fredrik Jonsson
#
.PHONY: all install clean

all:
	$(MAKE) -C ./bash/

install:
	$(MAKE) install -C ./bash/

clean:
	-rm -Rf *~ *.json *.csv
	$(MAKE) clean -C ./bash/
