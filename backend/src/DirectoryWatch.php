<?php
declare(strict_types=1);

use Workerman\Worker;

/** Linux notifications cover writes from socket workers, AI children and tools. */
final class DirectoryWatch {
    private $stream;
    private int $watch;
    public function __construct(private string $directory,private Closure $changed) {
        $this->stream=inotify_init();
        if ($this->stream===false) throw new RuntimeException('Cannot initialize filesystem notifications.');
        stream_set_blocking($this->stream,false);
        $this->attach();
        Worker::$globalEvent->onReadable($this->stream,function(): void {
            foreach (inotify_read($this->stream) ?: [] as $event) {
                if ($event['mask'] & (IN_DELETE_SELF|IN_MOVE_SELF|IN_IGNORED)) {
                    if ($event['wd']!==$this->watch) continue;
                    if ($event['mask'] & IN_MOVE_SELF) inotify_rm_watch($this->stream,$this->watch);
                    $this->attach(); ($this->changed)(null);
                } elseif ($event['mask'] & IN_Q_OVERFLOW) ($this->changed)(null);
                elseif ($event['mask'] & (IN_CLOSE_WRITE|IN_MOVED_TO)) ($this->changed)($event['name']);
            }
        });
    }
    private function attach(): void {
        if (!is_dir($this->directory) && !mkdir($this->directory,0700,true) && !is_dir($this->directory)) throw new RuntimeException('Cannot create watched directory.');
        $watch=inotify_add_watch($this->stream,$this->directory,IN_CLOSE_WRITE|IN_MOVED_TO|IN_DELETE_SELF|IN_MOVE_SELF);
        if ($watch===false) throw new RuntimeException('Cannot watch directory.');
        $this->watch=$watch;
    }
}
