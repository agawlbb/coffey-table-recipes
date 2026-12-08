<?php
declare(strict_types=1);

use Workerman\Timer;

/** One image per second while busy, no clock or directory scans while idle. */
final class PhotoOptimizerWorker {
    private DirectoryWatch $watch;
    private array $pending=[];
    private array $retry=[];
    private ?int $timer=null;
    private RecipeImageOptimizer $optimizer;
    public function __construct(string $directory) {
        $this->optimizer=new RecipeImageOptimizer($directory);
        $this->watch=new DirectoryWatch($directory,function(?string $name): void {
            if ($name===null) $this->recover(); else $this->enqueue($name);
        });
        $this->recover();
    }
    private function recover(): void { foreach ($this->optimizer->pending() as $name) $this->enqueue($name); }
    private function enqueue(string $name): void {
        if (!$this->optimizer->needsOptimization($name) || isset($this->retry[$name])) return;
        $this->pending[$name]=true;
        if ($this->timer===null) $this->timer=Timer::add(1,fn()=>$this->run(),[],false);
    }
    private function run(): void {
        $this->timer=null;
        $name=array_key_first($this->pending); unset($this->pending[$name]);
        try {
            $result=$this->optimizer->optimize($name);
            if (in_array($result['status'],['busy','source_changed'],true)) throw new RuntimeException('Photo not ready for optimization.');
        } catch (Throwable $error) {
            error_log('Photo optimization failed: '.$error->getMessage());
            $this->retry[$name]=Timer::add(30,function() use($name): void { unset($this->retry[$name]); $this->enqueue($name); },[],false);
        }
        if ($this->pending && $this->timer===null) $this->timer=Timer::add(1,fn()=>$this->run(),[],false);
    }
}
