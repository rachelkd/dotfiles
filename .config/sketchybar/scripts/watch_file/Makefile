CC=clang
CFLAGS=-std=c99 -Wall -Wextra -O2
TARGET=watch_file

all: $(TARGET)

$(TARGET): watch_file.c
	$(CC) $(CFLAGS) watch_file.c -o $(TARGET)

clean:
	rm -f $(TARGET)
