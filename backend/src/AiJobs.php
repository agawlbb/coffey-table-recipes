<?php
declare(strict_types=1);

/** Nonblocking bridge to isolated PHP workers. Socket heartbeats keep running. */
final class AiJobs {
    private array $jobs=[];
    private function loop(): \Workerman\Events\EventInterface { return \Workerman\Worker::$globalEvent; }
    public function __construct(private array $command=[PHP_BINARY,__DIR__.'/../ai-worker.php'], private string $label='AI', private int $timeout=600) {}

    public function start(string $key,array $request,callable $emit,callable $done,bool $finishOnDisconnect=false): void {
        if (isset($this->jobs[$key]) || count($this->jobs)>=4) throw new HttpError(409,$this->label==='AI'?'ai_busy':'account_busy',$this->label.' request is already running. Please wait.');
        $process=proc_open($this->command,[0=>['pipe','r'],1=>['pipe','w'],2=>['file','/dev/null','a']],$pipes);
        if (!is_resource($process)) throw new RuntimeException('Cannot start AI worker');
        $input=json_encode($request,JSON_THROW_ON_ERROR); $offset=0;
        while ($offset<strlen($input)) {
            $written=fwrite($pipes[0],substr($input,$offset));
            if ($written===false || $written===0) { fclose($pipes[0]); fclose($pipes[1]); proc_terminate($process); proc_close($process); throw new RuntimeException('Cannot submit AI request'); }
            $offset+=$written;
        }
        fclose($pipes[0]); stream_set_blocking($pipes[1],false);
        $job=(object)['process'=>$process,'pipe'=>$pipes[1],'buffer'=>'','started'=>microtime(true),'last'=>microtime(true),'emit'=>$emit,'done'=>$done,'message'=>'Preparing the request…','finish_on_disconnect'=>$finishOnDisconnect];
        $job->key=$key;
        $this->jobs[$key]=$job;
        $this->loop()->onReadable($job->pipe,fn()=>$this->read($job->key));
        $job->timeout=$this->loop()->delay($this->timeout,fn()=>$this->fail($job->key,$this->label.' took too long. Please try again.'));
        $job->progress=$this->loop()->repeat(10,function() use($job): void {
            if (microtime(true)-$job->last<10) return;
            $job->last=microtime(true);
            ($job->emit)(['type'=>'progress','message'=>$job->message,'elapsed_seconds'=>(int)($job->last-$job->started)]);
        });
        $emit(['type'=>'progress','message'=>'Preparing the request…','elapsed_seconds'=>0]);
    }

    private function read(string $key): void {
        if (!isset($this->jobs[$key])) return;
        $job=$this->jobs[$key];
        $job->buffer.=stream_get_contents($job->pipe);
        if (strlen($job->buffer)>16*1024*1024) { $this->fail($key,$this->label.' returned too much data. Please try a smaller request.'); return; }
        while (($end=strpos($job->buffer,"\n"))!==false) {
            $line=substr($job->buffer,0,$end); $job->buffer=substr($job->buffer,$end+1);
            try {
                $event=json_decode($line,true,32,JSON_THROW_ON_ERROR);
                if (!is_array($event)) throw new RuntimeException('Invalid worker output');
            } catch (Throwable $e) { $this->fail($key,$this->label.' could not complete this request. Please try again.'); return; }
            if (($event['type']??'')==='progress') {
                $job->message=$event['message']; $job->last=microtime(true);
                $event['elapsed_seconds']=(int)($job->last-$job->started); ($job->emit)($event);
            } elseif (in_array($event['type']??'', ['response','error'],true)) {
                ($job->emit)($event); $done=$job->done;
                $this->stop($key); $done($event['type']==='response',$event['data']??null); return;
            }
        }
        if (feof($job->pipe)) $this->fail($key,$this->label.' was interrupted. Please try again.');
    }

    private function fail(string $key,string $message): void {
        if (!isset($this->jobs[$key])) return;
        ($this->jobs[$key]->emit)(['type'=>'error','status'=>503,'error'=>['code'=>$this->label==='AI'?'ai_interrupted':'account_interrupted','message'=>$message]]);
        $done=$this->jobs[$key]->done; $this->stop($key); $done(false);
    }

    public function disconnect(string $key): void {
        if (!isset($this->jobs[$key])) return;
        if (!$this->jobs[$key]->finish_on_disconnect) { $this->stop($key); return; }
        // A confirmed mutation may already have changed Firebase. Let its SQL
        // cleanup finish, but never deliver an old identity's response after reauth.
        $this->jobs[$key]->emit=static function(){};
        $job=$this->jobs[$key]; $job->key='detached-'.$key.'-'.bin2hex(random_bytes(4));
        $this->jobs[$job->key]=$job;
        unset($this->jobs[$key]);
    }

    public function stop(string $key): void {
        if (!isset($this->jobs[$key])) return;
        $job=$this->jobs[$key]; unset($this->jobs[$key]);
        $this->loop()->offReadable($job->pipe);
        $this->loop()->offDelay($job->timeout); $this->loop()->offRepeat($job->progress);
        fclose($job->pipe);
        if (proc_get_status($job->process)['running']) proc_terminate($job->process);
        proc_close($job->process);
    }
}
