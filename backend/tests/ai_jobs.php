<?php
declare(strict_types=1);
require dirname(__DIR__).'/bootstrap.php';
\Workerman\Worker::$globalEvent=new \Workerman\Events\Select();
function recordJob(array &$events): Closure {
    return static function(array $event) use (&$events): void {
        $events[]=$event;
        if (in_array($event['type'],['response','error'],true)) \Workerman\Worker::$globalEvent->stop();
    };
}
function jobCheck(bool $ok): void { if (!$ok) throw new RuntimeException('AI job lifecycle regression'); }
function finishJob(AiJobs $jobs,array &$events): void {
    $loop=\Workerman\Worker::$globalEvent;
    $guard=$loop->delay(2,static fn()=>$loop->stop());
    $loop->run(); $loop->offDelay($guard);
}
$events=[]; $finished=[];
$jobs=new AiJobs([PHP_BINARY,'-r','stream_get_contents(STDIN); exit(1);']);
$jobs->start('1',[],recordJob($events),function($ok) use (&$finished){$finished[]=$ok;});
finishJob($jobs,$events);
jobCheck(end($events)['type']==='error' && $finished===[false]);
// A broken child never leaves its connection busy forever.
\Workerman\Worker::$globalEvent=new \Workerman\Events\Select();
$events=[];
$jobs->start('1',[],recordJob($events),static function(){});
finishJob($jobs,$events); jobCheck(end($events)['type']==='error');
\Workerman\Worker::$globalEvent=new \Workerman\Events\Select();
$jobs=new AiJobs([PHP_BINARY,'-r','stream_get_contents(STDIN); usleep(1000000);']);
$jobs->start('1',[],static function(){},static function(){});
try { $jobs->start('1',[],static function(){},static function(){}); throw new RuntimeException('Concurrent run accepted'); }
catch (HttpError $error) { jobCheck($error->errorCode==='ai_busy'); }
$start=microtime(true); $jobs->stop('1');
jobCheck(microtime(true)-$start<0.8);
$events=[];
$jobs=new AiJobs([PHP_BINARY,'-r','stream_get_contents(STDIN); exit(1);'],'Account',85);
$jobs->start('account',[],recordJob($events),static function(){});
finishJob($jobs,$events);
jobCheck(end($events)['error']['code']==='account_interrupted');
jobCheck(str_starts_with(end($events)['error']['message'],'Account'));
\Workerman\Worker::$globalEvent=new \Workerman\Events\Select();
$events=[]; $finished=[];
$jobs=new AiJobs([PHP_BINARY,'-r','stream_get_contents(STDIN); usleep(200000); echo "{\"type\":\"response\",\"data\":{}}\n";']);
$jobs->start('same-socket',[],recordJob($events),function($ok)use(&$finished){$finished[]=$ok;\Workerman\Worker::$globalEvent->stop();},true);
$jobs->disconnect('same-socket');
// Reauthentication must be able to use the original key while mutation completes.
$jobs->start('same-socket',[],static function(){},static function(){});
finishJob($jobs,$events);
jobCheck($finished===[true] && count($events)===1);
$jobs->stop('same-socket');
echo "AI/account worker crash recovery, duplicate-run protection, cancellation and detached mutation completion passed\n";
